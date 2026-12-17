import { createServer } from 'node:http';
import { readFileSync } from 'node:fs';

const html = readFileSync(new URL('./index.html', import.meta.url));
const orders = new Map([['order-7', 'Sample order'], ['order-8', null]]);
const openapi = {
  openapi: '3.0.3', info: { title: 'Synthetic browser-facing Orders BFF', version: '1.0.0' },
  paths: { '/api/orders/{orderId}': { get: {
    operationId: 'getBrowserOrder',
    parameters: [{ name: 'orderId', in: 'path', required: true, schema: { type: 'string' } }],
    responses: {
      200: { description: 'Browser order', content: { 'application/json': { schema: { $ref: '#/components/schemas/BrowserOrder' } } } },
      401: { $ref: '#/components/responses/Error' }, 404: { $ref: '#/components/responses/Error' }, 500: { $ref: '#/components/responses/Error' }
    }
  } } },
  components: {
    schemas: {
      BrowserOrder: { type: 'object', additionalProperties: false, required: ['id', 'displayName', 'status'], properties: {
        id: { type: 'string' }, displayName: { type: 'string', nullable: true }, status: { type: 'string' }
      } },
      ApiError: { type: 'object', additionalProperties: false, required: ['error'], properties: { error: { type: 'string' } } }
    },
    responses: { Error: { description: 'Browser-safe error', content: { 'application/json': { schema: { $ref: '#/components/schemas/ApiError' } } } } }
  }
};
let discoveryMutations = 0;
const discoveryHtml = `<!doctype html><title>Read-only discovery fixture</title>
<p id="guard">checking</p><script type="module">
await (await fetch('/api/discovery?access_token=secret-canary', {headers:{Authorization:'Bearer secret-canary'}})).json();
try { await fetch('/api/discovery-mutation', {method:'DELETE'}); document.querySelector('#guard').textContent='mutation reached server'; }
catch { document.querySelector('#guard').textContent='mutation blocked'; }
</script>`;

createServer((req, res) => {
  const url = new URL(req.url, 'http://127.0.0.1');
  const send = (status, body, type = 'application/json') => {
    res.writeHead(status, { 'Content-Type': type + '; charset=utf-8', 'Cache-Control': 'no-store' });
    res.end(body);
  };
  if (url.pathname === '/api/discovery-mutation' && req.method === 'DELETE') {
    discoveryMutations++;
    return send(200, '{"mutated":true}');
  }
  if (req.method !== 'GET') return send(405, '{}');
  if (url.pathname === '/health') return send(200, '{"ready":true}');
  if (url.pathname === '/api/openapi.json') return send(200, JSON.stringify(openapi));
  if (url.pathname === '/discover') return send(200, discoveryHtml, 'text/html');
  if (url.pathname === '/api/discovery-mutations') return send(200, JSON.stringify({ count: discoveryMutations }));
  if (url.pathname === '/api/discovery') {
    res.setHeader('traceparent', '00-0123456789abcdef0123456789abcdef-0123456789abcdef-01');
    res.setHeader('set-cookie', 'sid=secret-canary; HttpOnly');
    return send(200, '{"order":{"displayName":null,"email":"canary@corp.invalid"},"items":[{"quantity":2}]}');
  }
  const pageRoute = /^\/orders\/(order-[78])$/.exec(url.pathname);
  if (pageRoute) return send(200, html, 'text/html');
  const apiRoute = /^\/api\/orders\/(order-[0-9]+)$/.exec(url.pathname);
  if (!apiRoute) return send(404, '{}');
  const id = apiRoute[1];
  const fault = url.searchParams.get('fault');
  if (fault === '401' || fault === '500') return send(Number(fault), '{"error":"Simulated failure"}');
  if (fault === 'malformed') return send(200, '{"id":');
  if (!orders.has(id)) return send(404, '{"error":"Order not found"}');
  send(200, JSON.stringify({ id, status: 'ready', displayName: orders.get(id) }));
}).listen(43217, '127.0.0.1', () => console.log('http://127.0.0.1:43217/orders/order-7'));
