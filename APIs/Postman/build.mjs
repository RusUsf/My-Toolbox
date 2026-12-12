import { parseArgs, promisify } from 'node:util';
import { readFile, mkdir, writeFile } from 'node:fs/promises';
import converter from 'openapi-to-postmanv2';

const options = Object.fromEntries(
  ['spec','path','method','base','status','name','request'].map(key => [key, { type: 'string' }])
);
options.json = { type: 'boolean' };
const { values: args } = parseArgs({ options });
const { spec, path, method, base, status, name } = args;
if (!/^[a-zA-Z0-9_-]+$/.test(name ?? '') || !/^([1-5]\d\d)$/.test(status ?? '') ||
    !base || Boolean(spec) === Boolean(path)) {
  throw Error('Supply --name LABEL --base URL --status CODE and either --spec FILE_OR_URL or --path /route --method GET');
}
const target = new URL(base);
if (!['http:', 'https:'].includes(target.protocol) || target.username || target.password ||
    target.search || target.hash) throw Error('Use an HTTP base without credentials, query or fragment');

let input;
if (spec) {
  if (method) throw Error('Methods come from the spec');
  if (/^https?:\/\//i.test(spec)) {
    const response = await fetch(spec, { signal: AbortSignal.timeout(15000), redirect: 'error' });
    if (!response.ok) throw Error('Spec HTTP status ' + response.status);
    input = await response.text();
  } else input = await readFile(spec, 'utf8');
} else {
  if (!/^\/(?!\/)[^?#\s{}]*$/.test(path) || !['GET','HEAD','POST','PUT','PATCH','DELETE','OPTIONS'].includes(method))
    throw Error('Supply a concrete route without query/fragment and an uppercase HTTP method');
  input = JSON.stringify({
    openapi: '3.0.3', info: { title: name, version: '1' },
    paths: { [path]: { [method.toLowerCase()]: { responses: { [status]: { description: 'Expected' } } } } }
  });
}
const result = await promisify(converter.convert)({ type: 'string', data: input }, {
  folderStrategy: 'Paths', requestParametersResolution: 'Example'
});
if (!result.result) throw Error(result.reason);
const collection = result.output[0].data;
collection.info.name = name;
// Discard converter-generated identities so a rebuild of the same fixture stays stable.
delete collection.info._postman_id;
function stripIds(items) {
  for (const item of items) {
    delete item.id;
    if (item.item) stripIds(item.item);
    for (const example of item.response ?? []) delete example.id;
  }
}
stripIds(collection.item);
const tests = ['pm.test("Expected HTTP status", () => pm.response.to.have.status(' + status + '));'];
if (args.json) tests.push('pm.test("Valid JSON", () => { pm.response.json(); });');
collection.event = [{ listen: 'test', script: { type: 'text/javascript', exec: tests } }];
function requests(items) {
  return items.flatMap(item => item.item ? requests(item.item) : [item.request]);
}
const all = requests(collection.item);
if (!all.length) throw Error('No requests generated');
if (args.request) {
  if (!path || all.length !== 1) throw Error('--request requires one --path');
  const config = JSON.parse(await readFile(args.request, 'utf8'));
  for (const key of Object.keys(config)) {
    if (!['headers','query','body','expectedJson','schema','maxMs'].includes(key))
      throw Error('Unknown request option: ' + key);
  }
  const pairs = fields => {
    if (!fields || Array.isArray(fields) || typeof fields !== 'object')
      throw Error('Expected a JSON object of string values');
    return Object.entries(fields).map(([key, value]) => {
      if (!key || typeof value !== 'string' || /[\r\n]/.test(key + value))
        throw Error('Use single-line string keys and values');
      return { key, value };
    });
  };
  const request = all[0];
  request.url.query = pairs(config.query ?? {});
  request.header = pairs(config.headers ?? {});
  if ('body' in config) {
    if (['GET','HEAD'].includes(method)) throw Error('Choose a body-capable method');
    if (!request.header.some(h => h.key.toLowerCase() === 'content-type'))
      request.header.push({ key: 'Content-Type', value: 'application/json' });
    request.body = {
      mode: 'raw', raw: JSON.stringify(config.body, null, 2),
      options: { raw: { language: 'json' } }
    };
  }
  if ('expectedJson' in config) {
    const literal = JSON.stringify(JSON.stringify(config.expectedJson));
    tests.push('pm.test("Response matches fixture", () => pm.expect(pm.response.json()).to.eql(JSON.parse(' + literal + ')));');
  }
  if ('schema' in config) {
    if (!config.schema || typeof config.schema !== 'object' || Array.isArray(config.schema))
      throw Error('schema must be a JSON Schema object');
    tests.push('pm.test("Response schema", () => pm.response.to.have.jsonSchema(' +
      JSON.stringify(config.schema) + '));');
  }
  if ('maxMs' in config) {
    if (!Number.isSafeInteger(config.maxMs) || config.maxMs <= 0) throw Error('maxMs must be a positive integer');
    tests.push('pm.test("Response time budget", () => pm.expect(pm.response.responseTime).to.be.at.most(' +
      config.maxMs + '));');
  }
}
for (const request of all) {
  if (request.url.host?.join('.') !== '{{baseUrl}}' || request.url.protocol)
    throw Error('Review operation-specific servers before conversion. Expected a shared baseUrl.');
}
collection.variable = collection.variable.filter(v => v.key !== 'baseUrl');
const environment = {
  name, _postman_variable_scope: 'environment',
  values: [{ key: 'baseUrl', value: target.href.replace(/\/$/, ''), enabled: true }]
};
await mkdir('output', { recursive: true });
for (const [kind, data] of Object.entries({ collection, environment })) {
  const file = 'output/' + name + '.postman_' + kind + '.json';
  await writeFile(file, JSON.stringify(data, null, 2) + '\n');
  console.log(file);
}
console.log(all.length + ' request(s) generated. No collection executed.');
