import { chromium } from '@playwright/test';
import { mkdir, writeFile } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import { createInterface } from 'node:readline/promises';

const mutationMethods = new Set(['POST', 'PUT', 'PATCH', 'DELETE']);

function jsonType(value) {
  if (value === null) return 'null';
  if (Array.isArray(value)) return 'array';
  if (typeof value === 'number') return Number.isInteger(value) ? 'integer' : 'number';
  return typeof value;
}

function flatten(value, prefix = '', result = new Map()) {
  const type = jsonType(value);
  if (type === 'object') {
    const entries = Object.entries(value);
    if (!entries.length && prefix) result.set(prefix, new Set(['object']));
    for (const [key, child] of entries) flatten(child, prefix ? `${prefix}.${key}` : key, result);
  } else if (type === 'array') {
    if (!value.length) result.set(prefix, new Set(['array']));
    for (const child of value) flatten(child, `${prefix}[]`, result);
  } else {
    if (!result.has(prefix)) result.set(prefix, new Set());
    result.get(prefix).add(type);
  }
  return result;
}

function traceId(headers) {
  const parent = headers.traceparent;
  const match = parent?.match(/^[\da-f]{2}-([\da-f]{32})-[\da-f]{16}-[\da-f]{2}$/i);
  if (match) return match[1].toLowerCase();
  for (const name of ['x-correlation-id', 'x-request-id']) {
    const value = headers[name];
    if (/^[A-Za-z0-9][A-Za-z0-9._:-]{0,127}$/.test(value ?? '')) return value;
  }
  return null;
}

export async function installReadOnlyDiscovery(page, { allowReadOnlyPost = false } = {}) {
  const records = [];
  const pending = new Set();
  await page.route('**/*', async route => {
    const method = route.request().method().toUpperCase();
    if (mutationMethods.has(method) && !(method === 'POST' && allowReadOnlyPost)) {
      await route.abort('blockedbyclient');
    } else await route.continue();
  });
  page.on('response', response => {
    const task = (async () => {
      const headers = response.headers();
      const contentType = headers['content-type'] ?? '';
      if (!/json/i.test(contentType)) return;
      let payload;
      try { payload = JSON.parse(await response.text()); } catch { return; }
      const url = new URL(response.url());
      const schema = Object.fromEntries([...flatten(payload)].sort(([a], [b]) => a.localeCompare(b))
        .map(([key, types]) => [key, [...types].sort().join('|')]));
      records.push({
        page: new URL(page.url()).pathname,
        method: response.request().method(),
        host: url.hostname.toLowerCase(),
        path: url.pathname,
        status: response.status(),
        traceId: traceId(headers),
        responseSchema: schema
      });
    })();
    pending.add(task);
    task.finally(() => pending.delete(task));
  });
  return async outputPath => {
    await Promise.allSettled([...pending]);
    const artifact = { generatedAt: new Date().toISOString(), requests: records };
    if (outputPath) {
      await mkdir(dirname(resolve(outputPath)), { recursive: true });
      await writeFile(outputPath, JSON.stringify(artifact, null, 2) + '\n', { encoding: 'utf8', mode: 0o600 });
    }
    return artifact;
  };
}

function parseArgs(args) {
  const options = { headed: false, allowReadOnlyPost: false, output: './UI/Playwright/artifacts/discovery.json' };
  for (let i = 0; i < args.length; i++) {
    const arg = args[i];
    if (arg === '--headed') options.headed = true;
    else if (arg === '--allow-read-only-post') options.allowReadOnlyPost = true;
    else if (['--url', '--output', '--wait-ms', '--browser'].includes(arg)) options[arg.slice(2).replace('-', '')] = args[++i];
    else throw Error(`Unknown argument: ${arg}`);
  }
  if (!options.url) throw Error('Usage: node discover.mjs --url <dev-or-qa-url> [--headed] [--browser msedge|chrome] [--output path] [--wait-ms 5000] [--allow-read-only-post]');
  if (!['http:', 'https:'].includes(new URL(options.url).protocol)) throw Error('--url must use http or https.');
  if (options.waitms !== undefined && (!/^\d+$/.test(options.waitms) || Number(options.waitms) > 3600000)) throw Error('--wait-ms must be 0..3600000.');
  return options;
}

async function main() {
  const options = parseArgs(process.argv.slice(2));
  const channel = options.browser ?? process.env.LAB_BROWSER ?? 'msedge';
  if (!['msedge', 'chrome'].includes(channel)) throw Error('--browser must be msedge or chrome (system browser only).');
  const browser = await chromium.launch({ channel, headless: !options.headed });
  try {
    const context = await browser.newContext(); // Ephemeral profile; no storageState is read or written.
    const page = await context.newPage();
    const finish = await installReadOnlyDiscovery(page, options);
    await page.goto(options.url, { waitUntil: 'domcontentloaded' });
    if (options.waitms !== undefined) await page.waitForTimeout(Number(options.waitms));
    else if (options.headed) {
      const prompt = createInterface({ input: process.stdin, output: process.stdout });
      await prompt.question('Complete SSO/MFA in the browser, explore read-only pages, then press Enter here. ');
      prompt.close();
    } else await page.waitForLoadState('networkidle').catch(() => {});
    const artifact = await finish(options.output);
    process.stdout.write(`Wrote ${artifact.requests.length} sanitized API observations to ${options.output}\n`);
  } finally { await browser.close(); }
}

if (process.argv[1] && import.meta.url === new URL(`file://${resolve(process.argv[1]).replaceAll('\\', '/')}`).href) {
  main().catch(error => { process.stderr.write(error.message + '\n'); process.exitCode = 1; });
}
