import { fork, spawnSync } from 'node:child_process';
import { once } from 'node:events';
import assert from 'node:assert/strict';
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';

process.chdir(fileURLToPath(new URL('.', import.meta.url)));

function run(...args) {
  const result = spawnSync(process.execPath, args, { encoding: 'utf8', timeout: 45000 });
  if (result.error) throw result.error;
  const text = result.stdout + result.stderr;
  if (result.status !== 0) console.log(text);
  return { status: result.status, text };
}
const server = fork('./server.mjs', ['0']);
try {
  const [base] = await once(server, 'message', { signal: AbortSignal.timeout(10000) });
  await mkdir('output', { recursive: true });
  await writeFile('output/swagger.json', JSON.stringify({
    swagger: '2.0', info: { title: 'Legacy', version: '1' },
    paths: { '/ping': { get: { responses: { 200: { description: 'OK' } } } } }
  }));
  for (const [name, source] of [
    ['test-data', ['--path', '/echo', '--method', 'POST', '--request', 'sample.json']],
    ['test-missing', ['--path', '/missing', '--method', 'GET']],
    ['test-echo', ['--path', '/echo', '--method', 'POST', '--request', 'echo.json']],
    ['test-swagger', ['--spec', 'output/swagger.json']],
    ['test-file', ['--spec', 'openapi.json']],
    ['test-url', ['--spec', base + '/openapi.json']],
    ['test-path', ['--path', '/ping', '--method', 'GET']]
  ]) {
    const args = ['build.mjs', '--name', name, '--base', base, '--status',
      name === 'test-missing' ? '404' : '200', '--json', ...source];
    const build = run(...args);
    assert.equal(build.status, 0);
    if (name === 'test-file') {
      const file = 'output/test-file.postman_collection.json';
      const first = await readFile(file, 'utf8');
      assert.equal(run(...args).status, 0);
      assert.equal(await readFile(file, 'utf8'), first);
    }
    const data = ['--env-var','label=default','--env-var','marker=from-environment','-d','rows.json'];
    const result = run('node_modules/postman-cli/bin/postman.js', 'collection', 'run',
      'output/' + name + '.postman_collection.json', '-e', 'output/' + name + '.postman_environment.json',
      '-r', 'json', '--reporter-json-export', 'output/' + name + '.run.json',
      '--no-report-events', ...(name === 'test-data' ? data : []));
    assert.equal(result.status, 0);
    const { run: report } = JSON.parse(await readFile('output/' + name + '.run.json', 'utf8'));
    const tests = report.executions.flatMap(e => e.tests.filter(t => t.status === 'passed').map(t => t.name));
    assert.ok(tests.includes('Expected HTTP status'));
    assert.ok(tests.includes('Valid JSON'));
    if (name === 'test-echo') assert.ok(tests.includes('Response matches fixture'));
    if (name === 'test-data') {
      assert.equal(report.summary.tests.passed, 8);
      assert.deepEqual(report.executions.map(e =>
        e.requestExecuted.url.query.find(q => q.key === 'label').value), ['alpha', 'beta']);
    }
    console.log('PASS ' + name);
  }
  const bad = run('build.mjs', '--name', 'wrong', '--base', base, '--status', '201',
    '--path', '/ping', '--method', 'GET');
  assert.equal(bad.status, 0);
  const failed = spawnSync(process.execPath, ['node_modules/postman-cli/bin/postman.js',
    'collection', 'run', 'output/wrong.postman_collection.json', '-e',
    'output/wrong.postman_environment.json', '--no-report-events',
    '-r', 'json', '--reporter-json-export', 'output/wrong.run.json'],
    { encoding: 'utf8', timeout: 45000 });
  assert.equal(failed.status, 1);
  const negative = JSON.parse(await readFile('output/wrong.run.json', 'utf8'));
  assert.equal(negative.run.summary.tests.failed, 1);
  console.log('PASS unexpected status fails the run');
} finally {
  server.kill();
}
