import { createServer } from 'node:http';
import { readFile } from 'node:fs/promises';
import { generateClient } from './generate-client.mjs';
import { assertExchange } from './contract.mjs';

const load = async name => JSON.parse(await readFile(new URL(name, import.meta.url), 'utf8'));
const specs = {
  data10: await load('./orders-data.openapi.json'), data11: await load('./orders-data.v1_1.openapi.json'),
  bff: await load('./orders-bff.openapi.json')
};
const problem = (status, detail) => ({ type: 'about:blank', title: status === 404 ? 'Not Found' : status === 400 ? 'Bad Request' : 'Upstream Error', status, detail, traceId: 'synthetic-trace-42' });
const send = (res, status, body, contentType = status >= 400 ? 'application/problem+json' : 'application/json') => {
  const text = JSON.stringify(body);
  res.writeHead(status, { 'content-type': `${contentType}; charset=utf-8`, 'content-length': Buffer.byteLength(text), 'cache-control': 'no-store' });
  res.end(text);
};
const sendValidated = (res, spec, pathTemplate, status, body) => {
  const contentType = status >= 400 ? 'application/problem+json' : 'application/json';
  assertExchange(spec, { method: 'GET', pathTemplate, status, contentType, body });
  send(res, status, body, contentType);
};
const listen = server => new Promise((resolve, reject) => {
  server.once('error', reject);
  server.listen(0, '127.0.0.1', () => { server.off('error', reject); resolve(`http://127.0.0.1:${server.address().port}`); });
});
const close = server => new Promise((resolve, reject) => server.close(error => error ? reject(error) : resolve()));

function validateRequest(spec, req, url, pathTemplate) {
  const operation = spec.paths[pathTemplate]?.[req.method.toLowerCase()];
  if (!operation) return ['operation is not documented'];
  const values = { path: { orderId: decodeURIComponent(url.pathname.split('/').at(-1)) }, header: req.headers, query: Object.fromEntries(url.searchParams) };
  const errors = [];
  for (const parameter of operation.parameters || []) {
    const value = values[parameter.in]?.[parameter.name.toLowerCase()] ?? values[parameter.in]?.[parameter.name];
    if (parameter.required && (value === undefined || value === '')) errors.push(`missing required ${parameter.in} parameter ${parameter.name}`);
    if (value !== undefined && parameter.schema?.enum && !parameter.schema.enum.includes(value)) errors.push(`${parameter.name} is outside enum`);
  }
  const queryNames = new Set((operation.parameters || []).filter(parameter => parameter.in === 'query').map(parameter => parameter.name));
  for (const name of url.searchParams.keys()) if (!queryNames.has(name)) errors.push(`undocumented query parameter ${name}`);
  return errors;
}

function order(id, version) {
  if (!['order-7', 'order-8'].includes(id)) return undefined;
  const base = { id, status: 'ready', displayName: id === 'order-7' ? 'Sample order' : null, internalCost: id === 'order-7' ? 42 : 18 };
  return version === 'v1.1' ? { ...base, status: id === 'order-7' ? 'expedited' : 'ready', fulfillmentTier: id === 'order-7' ? 'priority' : null } : base;
}

async function startProvider(provider) {
  const version = provider === 'v1.1' ? 'v1.1' : 'v1.0';
  const spec = version === 'v1.1' ? specs.data11 : specs.data10;
  const isMock = provider === 'mock';
  const server = createServer((req, res) => {
    const url = new URL(req.url, 'http://127.0.0.1');
    const match = /^\/orders\/([^/]+)$/.exec(url.pathname);
    if (req.method !== 'GET' || !match) return send(res, 404, problem(404, 'Route not found.'));
    const errors = validateRequest(spec, req, url, '/orders/{orderId}');
    if (errors.length) return sendValidated(res, spec, '/orders/{orderId}', 400, problem(400, errors.join('; ')));
    const value = order(decodeURIComponent(match[1]), version);
    if (!value) return sendValidated(res, spec, '/orders/{orderId}', 404, problem(404, 'Synthetic order was not found.'));
    sendValidated(res, spec, '/orders/{orderId}', 200, value);
  });
  return { server, origin: await listen(server), spec, kind: isMock ? 'spec-mock' : `data-api-${version}` };
}

async function startBff(upstream) {
  await generateClient();
  const { createOrdersDataClient } = await import(`./output/orders-data-client.mjs?generated=${Date.now()}`);
  const client = createOrdersDataClient({ baseUrl: upstream.origin, validationSpec: upstream.spec });
  const server = createServer(async (req, res) => {
    const url = new URL(req.url, 'http://127.0.0.1');
    const match = /^\/api\/orders\/([^/]+)$/.exec(url.pathname);
    if (req.method !== 'GET' || !match) return send(res, 404, problem(404, 'BFF route not found.'));
    try {
      const result = await client.getOrder(decodeURIComponent(match[1]));
      if (result.status !== 200) return sendValidated(res, specs.bff, '/api/orders/{orderId}', result.status, result.problem);
      const source = result.data;
      sendValidated(res, specs.bff, '/api/orders/{orderId}', 200, {
        id: source.id,
        displayName: source.displayName,
        statusLabel: source.status.value === 'unknown_future_value' ? 'Status unavailable' : source.status.value[0].toUpperCase() + source.status.value.slice(1),
        isExpedited: source.status.raw === 'expedited'
      });
    } catch (error) { sendValidated(res, specs.bff, '/api/orders/{orderId}', 500, problem(500, `Contract-safe upstream failure: ${error.message}`)); }
  });
  return { server, origin: await listen(server) };
}

export async function startLab({ provider = 'mock' } = {}) {
  if (!['mock', 'v1.0', 'v1.1'].includes(provider)) throw new Error('provider must be mock, v1.0, or v1.1');
  const upstream = await startProvider(provider);
  const bff = await startBff(upstream);
  return {
    origins: { dataApi: upstream.origin, bff: bff.origin }, provider: upstream.kind,
    specs: { data: upstream.spec, bff: specs.bff },
    async stop() { await Promise.all([close(bff.server), close(upstream.server)]); }
  };
}
