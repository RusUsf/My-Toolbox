import { access, mkdir, readFile, writeFile } from 'node:fs/promises';
import { diffSpecs, lintSpec, validateExchange } from './contract.mjs';
import { generateClient } from './generate-client.mjs';
import { startLab } from './lab.mjs';

const load = async name => JSON.parse(await readFile(new URL(name, import.meta.url), 'utf8'));
const data10 = await load('./orders-data.openapi.json');
const data11 = await load('./orders-data.v1_1.openapi.json');
const bffSpec = await load('./orders-bff.openapi.json');
const summary = { schemaVersion: 1, startedAtUtc: new Date().toISOString(), environment: { node: process.version, networkScope: 'IPv4 loopback ephemeral ports' }, command: 'node ./APIs/OpenAPI/test.mjs', cases: [] };

async function call(url, headers = {}) {
  const response = await fetch(url, { headers });
  const contentType = response.headers.get('content-type') || '';
  return { status: response.status, contentType, body: await response.json() };
}
async function check(name, action) {
  try { const observed = await action(); summary.cases.push({ name, status: 'passed', observed: observed || 'condition satisfied' }); }
  catch (error) { summary.cases.push({ name, status: 'failed', observed: error.message }); }
}
const assert = (condition, message) => { if (!condition) throw new Error(message); };
const exchange = (result, spec, pathTemplate = '/orders/{orderId}') => validateExchange(spec, { method: 'GET', pathTemplate, ...result });
const clone = value => structuredClone(value);

await check('Data API v1.0 lint', () => assert(lintSpec(data10).length === 0, JSON.stringify(lintSpec(data10))));
await check('BFF lint', () => assert(lintSpec(bffSpec).length === 0, JSON.stringify(lintSpec(bffSpec))));
await check('Defective spec returns actionable lint rule IDs', () => {
  const broken = clone(data10); delete broken.paths['/orders/{orderId}'].get.operationId;
  broken.paths['/orders/{orderId}'].get.responses['400'] = { description: 'wrong media', content: { 'application/json': {} } };
  broken.components.schemas.Untyped = { type: 'object' };
  const ids = new Set(lintSpec(broken).map(issue => issue.ruleId));
  assert(['OPERATION_ID', 'PROBLEM_MEDIA_TYPE', 'OBJECT_PROPERTIES', 'OBJECT_REQUIRED', 'OBJECT_ADDITIONAL_PROPERTIES'].every(id => ids.has(id)), `rules: ${[...ids].join(', ')}`);
  return [...ids].join(', ');
});
await check('v1.0 to v1.1 is additive with open-enum tolerance', () => {
  const diff = diffSpecs(data10, data11); assert(diff.breaking.length === 0, diff.breaking.join('; ')); assert(diff.additive.length >= 3, 'Expected additive changes.'); return `${diff.additive.length} additive`;
});
for (const [name, mutate, expected] of [
  ['removed required response field', spec => { delete spec.components.schemas.Order.properties.displayName; }, 'removed required response property'],
  ['response becomes nullable', spec => { spec.components.schemas.Order.properties.internalCost.nullable = true; }, 'response became nullable'],
  ['required query parameter added', spec => { spec.paths['/orders/{orderId}'].get.parameters.push({ name: 'region', in: 'query', required: true, schema: { type: 'string' } }); }, 'added required request parameter'],
  ['response property type changes', spec => { spec.components.schemas.Order.properties.internalCost.type = 'string'; }, 'incompatible type']
]) await check(`Diff rejects ${name}`, () => { const next = clone(data10); mutate(next); const messages = diffSpecs(data10, next).breaking; assert(messages.some(message => message.includes(expected)), messages.join('; ')); return messages.find(message => message.includes(expected)); });
await check('Generator writes a fresh typed ESM client', async () => { const path = await generateClient(); await access(path); const text = await readFile(path, 'utf8'); assert(text.includes('KnownOrderStatus') && text.includes('unknown_future_value'), 'Generated client lacks open-enum typing.'); return path; });

let lab = await startLab({ provider: 'mock' });
try {
  await check('Day-1 mock and BFF return order-7', async () => { const result = await call(`${lab.origins.bff}/api/orders/order-7`); assert(result.status === 200 && result.body.displayName === 'Sample order', JSON.stringify(result)); return 'HTTP 200 Sample order'; });
  await check('Day-1 mock and BFF preserve nullable order-8', async () => { const result = await call(`${lab.origins.bff}/api/orders/order-8`); assert(result.status === 200 && result.body.displayName === null, JSON.stringify(result)); return 'HTTP 200 displayName null'; });
  await check('Day-1 mock and BFF return RFC 9457 404', async () => { const result = await call(`${lab.origins.bff}/api/orders/order-99`); assert(result.status === 404 && result.contentType.startsWith('application/problem+json') && result.body.traceId, JSON.stringify(result)); return 'HTTP 404 problem+json'; });
  await check('Spec mock rejects invalid BFF request', async () => { const result = await call(`${lab.origins.dataApi}/orders/order-7`); assert(result.status === 400 && result.body.detail.includes('x-correlation-id'), JSON.stringify(result)); return 'HTTP 400 missing x-correlation-id'; });
} finally { await lab.stop(); }

lab = await startLab({ provider: 'v1.0' });
try {
  for (const [name, path, expected] of [['200', '/orders/order-7', 200], ['400', '/orders/order-7', 400], ['404', '/orders/order-99', 404]]) await check(`Provider v1.0 ${name} conforms`, async () => {
    const headers = expected === 400 ? {} : { 'x-correlation-id': 'synthetic-test-42' }; const result = await call(lab.origins.dataApi + path, headers);
    const validation = exchange(result, data10); assert(result.status === expected && validation.valid, `${JSON.stringify(result)} ${validation.errors.join('; ')}`); return `HTTP ${result.status} validated`;
  });
  await check('Provider drift is rejected', () => { const result = validateExchange(data10, { method: 'GET', pathTemplate: '/orders/{orderId}', status: 200, contentType: 'application/json', body: { id: 'order-7', status: 'ready', displayName: 12345, internalCost: null } }); assert(!result.valid && result.errors.some(error => error.includes('displayName')) && result.errors.some(error => error.includes('internalCost')), result.errors.join('; ')); return result.errors.join('; '); });
  await check('BFF shape conforms and strips internalCost', async () => { const result = await call(`${lab.origins.bff}/api/orders/order-7`); const validation = exchange(result, bffSpec, '/api/orders/{orderId}'); assert(validation.valid && !Object.hasOwn(result.body, 'internalCost'), `${validation.errors.join('; ')} ${JSON.stringify(result.body)}`); return 'BFF validated; internalCost absent'; });
} finally { await lab.stop(); }

lab = await startLab({ provider: 'v1.1' });
try {
  await check('Old BFF client survives Data API v1.1 open enum', async () => { const result = await call(`${lab.origins.bff}/api/orders/order-7`); assert(result.status === 200 && result.body.statusLabel === 'Status unavailable' && result.body.isExpedited === true && !Object.hasOwn(result.body, 'fulfillmentTier'), JSON.stringify(result)); return 'HTTP 200, unknown enum normalized, new upstream field stripped'; });
} finally { await lab.stop(); }

summary.finishedAtUtc = new Date().toISOString();
summary.counts = { total: summary.cases.length, passed: summary.cases.filter(item => item.status === 'passed').length, failed: summary.cases.filter(item => item.status === 'failed').length };
await mkdir(new URL('./output/', import.meta.url), { recursive: true });
await writeFile(new URL('./output/openapi-test-summary.json', import.meta.url), `${JSON.stringify(summary, null, 2)}\n`, 'utf8');
console.log(JSON.stringify({ artifact: 'APIs/OpenAPI/output/openapi-test-summary.json', ...summary.counts }));
if (summary.counts.failed) { for (const item of summary.cases.filter(value => value.status === 'failed')) console.error(`${item.name}: ${item.observed}`); process.exitCode = 1; }
