import { createServer } from 'node:http';
import { readFileSync } from 'node:fs';
import { randomBytes } from 'node:crypto';

const html = readFileSync(new URL('./index.html', import.meta.url));
const listHtml = readFileSync(new URL('./orders.html', import.meta.url));
// Synthetic fixtures. order-7 and order-8 are read-only; only order-9 accepts PATCH.
const orders = new Map([
  ['order-7', 'Sample order', 'ready'], ['order-8', null, 'ready'],
  ['order-9', 'Draft intake', 'pending'], ['order-10', 'Nightly export', 'archived']
].map(([id, displayName, status]) => [id, { id, displayName, status }]));
const mutable = new Set(['order-9']);
const statuses = ['ready', 'pending', 'archived'];

const ref = name => ({ $ref: '#/components/schemas/' + name });
const json = schema => ({ 'application/json': { schema } });
const traced = { traceparent: { $ref: '#/components/headers/Traceparent' } };
const orderIdParam = { name: 'orderId', in: 'path', required: true, schema: { type: 'string' } };
const problem = { $ref: '#/components/responses/Problem' };
const openapi = {
  openapi: '3.0.3', info: { title: 'Synthetic browser-facing Orders BFF', version: '1.1.0' },
  paths: {
    '/api/orders': { get: {
      operationId: 'listBrowserOrders',
      parameters: [
        { name: 'status', in: 'query', required: false, schema: { type: 'string', enum: statuses } },
        { name: 'q', in: 'query', required: false, description: 'Case-insensitive match on id or displayName', schema: { type: 'string' } },
        { name: 'cursor', in: 'query', required: false, description: 'Opaque nextCursor from the same filters', schema: { type: 'string' } },
        { name: 'limit', in: 'query', required: false, schema: { type: 'integer', minimum: 1, maximum: 50, default: 2 } }
      ],
      responses: { 200: { description: 'One page of browser orders', headers: traced, content: json(ref('OrderPage')) }, 400: problem }
    } },
    '/api/orders/{orderId}': {
      get: {
        operationId: 'getBrowserOrder',
        parameters: [orderIdParam],
        responses: {
          200: { description: 'Browser order', content: json(ref('BrowserOrder')) },
          401: { $ref: '#/components/responses/Error' }, 404: { $ref: '#/components/responses/Error' }, 500: { $ref: '#/components/responses/Error' }
        }
      },
      patch: {
        operationId: 'renameBrowserOrder',
        parameters: [orderIdParam],
        requestBody: { required: true, content: json(ref('DisplayNameUpdate')) },
        responses: {
          200: { description: 'Renamed browser order', headers: traced, content: json(ref('BrowserOrder')) },
          400: problem, 404: problem, 409: problem
        }
      }
    }
  },
  components: {
    schemas: {
      BrowserOrder: { type: 'object', additionalProperties: false, required: ['id', 'displayName', 'status'], properties: {
        id: { type: 'string' }, displayName: { type: 'string', nullable: true }, status: { type: 'string' }
      } },
      OrderPage: { type: 'object', additionalProperties: false, required: ['items', 'nextCursor'], properties: {
        items: { type: 'array', items: ref('BrowserOrder') }, nextCursor: { type: 'string', nullable: true }
      } },
      DisplayNameUpdate: { type: 'object', additionalProperties: false, required: ['displayName'], properties: {
        displayName: { type: 'string', nullable: true, minLength: 1, maxLength: 40, pattern: '\\S' }
      } },
      ProblemDetails: { type: 'object', additionalProperties: false, required: ['type', 'title', 'status', 'detail', 'traceId'], properties: {
        type: { type: 'string' }, title: { type: 'string' }, status: { type: 'integer' }, detail: { type: 'string' }, traceId: { type: 'string' }
      } },
      ApiError: { type: 'object', additionalProperties: false, required: ['error'], properties: { error: { type: 'string' } } }
    },
    headers: { Traceparent: { description: 'W3C trace context', schema: { type: 'string', pattern: '^00-[0-9a-f]{32}-[0-9a-f]{16}-0[01]$' } } },
    responses: {
      Error: { description: 'Browser-safe error', content: json(ref('ApiError')) },
      Problem: { description: 'RFC 9457 problem details', headers: traced,
        content: { 'application/problem+json': { schema: ref('ProblemDetails') } } }
    }
  }
};
let discoveryMutations = 0;
const discoveryHtml = `<!doctype html><title>Read-only discovery fixture</title>
<p id="guard">checking</p><script type="module">
await (await fetch('/api/discovery?access_token=secret-canary', {headers:{Authorization:'Bearer secret-canary'}})).json();
try { await fetch('/api/discovery-mutation', {method:'DELETE'}); document.querySelector('#guard').textContent='mutation reached server'; }
catch { document.querySelector('#guard').textContent='mutation blocked'; }
</script>`;

// Cursors are opaque and bound to the filters that produced them.
const encodeCursor = (offset, filter) => Buffer.from(JSON.stringify({ offset, filter })).toString('base64url');
function decodeCursor(cursor, filter) {
  try {
    const value = JSON.parse(Buffer.from(cursor, 'base64url').toString());
    if (Number.isInteger(value.offset) && value.offset >= 0 && value.filter === filter) return value.offset;
  } catch { /* fall through to invalid */ }
}
function renameError(contentType, raw) {
  if (!/^application\/json\b/i.test(contentType || '')) return 'Content-Type must be application/json.';
  let body;
  try { body = JSON.parse(raw); } catch { return 'Body must be valid JSON.'; }
  if (!body || typeof body !== 'object' || Array.isArray(body) || Object.keys(body).join() !== 'displayName') {
    return 'Body must be an object with only displayName.';
  }
  const name = body.displayName;
  if (name === null) return;
  if (typeof name !== 'string') return 'displayName must be a string or null.';
  if (!name.trim()) return 'displayName must not be blank.';
  if (name.trim().length > 40) return 'displayName must be 40 characters or fewer.';
}

createServer(async (req, res) => {
  const url = new URL(req.url, 'http://127.0.0.1');
  const send = (status, body, type = 'application/json') => {
    res.writeHead(status, { 'Content-Type': type + '; charset=utf-8', 'Cache-Control': 'no-store' });
    res.end(body);
  };
  const traceId = randomBytes(16).toString('hex');
  const sendTraced = (status, payload, type) => {
    res.setHeader('traceparent', `00-${traceId}-${randomBytes(8).toString('hex')}-01`);
    send(status, JSON.stringify(payload), type);
  };
  const sendProblem = (status, kind, title, detail) =>
    sendTraced(status, { type: 'urn:order-lab:problem:' + kind, title, status, detail, traceId }, 'application/problem+json');

  if (url.pathname === '/api/discovery-mutation' && req.method === 'DELETE') {
    discoveryMutations++;
    return send(200, '{"mutated":true}');
  }
  const apiRoute = /^\/api\/orders\/(order-[0-9]+)$/.exec(url.pathname);
  if (apiRoute && req.method === 'PATCH') {
    let raw = '';
    for await (const chunk of req) raw += chunk;
    const order = orders.get(apiRoute[1]);
    if (!order) return sendProblem(404, 'not-found', 'Order not found', `${apiRoute[1]} was not found.`);
    if (!mutable.has(order.id)) return sendProblem(409, 'read-only', 'Read-only fixture', `${order.id} is a read-only fixture; rename order-9.`);
    const detail = renameError(req.headers['content-type'], raw);
    if (detail) return sendProblem(400, 'validation', 'Invalid display name', detail);
    order.displayName = JSON.parse(raw).displayName?.trim() ?? null;
    return sendTraced(200, order);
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
  if (url.pathname === '/orders') return send(200, listHtml, 'text/html');
  if (/^\/orders\/order-[0-9]+$/.test(url.pathname)) return send(200, html, 'text/html');
  if (url.pathname === '/api/orders') {
    const query = url.searchParams;
    const status = query.get('status');
    if (status !== null && !statuses.includes(status)) {
      return sendProblem(400, 'validation', 'Invalid query', `status must be one of ${statuses.join(', ')}.`);
    }
    const limit = query.has('limit') ? Number(query.get('limit')) : 2;
    if (!Number.isInteger(limit) || limit < 1 || limit > 50) {
      return sendProblem(400, 'validation', 'Invalid query', 'limit must be an integer from 1 to 50.');
    }
    const needle = (query.get('q') ?? '').trim().toLowerCase();
    const filter = `${status ?? ''}|${needle}`;
    const offset = query.has('cursor') ? decodeCursor(query.get('cursor'), filter) : 0;
    if (offset === undefined) return sendProblem(400, 'validation', 'Invalid query', 'cursor is not valid for these filters.');
    const matches = [...orders.values()].filter(order => (!status || order.status === status) &&
      (!needle || order.id.includes(needle) || order.displayName?.toLowerCase().includes(needle)));
    const nextCursor = offset + limit < matches.length ? encodeCursor(offset + limit, filter) : null;
    return sendTraced(200, { items: matches.slice(offset, offset + limit), nextCursor });
  }
  if (!apiRoute) return send(404, '{}');
  const id = apiRoute[1];
  const fault = url.searchParams.get('fault');
  if (fault === '401' || fault === '500') return send(Number(fault), '{"error":"Simulated failure"}');
  if (fault === 'malformed') return send(200, '{"id":');
  if (!orders.has(id)) return send(404, '{"error":"Order not found"}');
  send(200, JSON.stringify(orders.get(id)));
}).listen(43217, '127.0.0.1', () => console.log('http://127.0.0.1:43217/orders'));
