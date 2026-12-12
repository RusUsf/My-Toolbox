import { createServer } from 'node:http';
import { readFileSync } from 'node:fs';

const html = readFileSync(new URL('./index.html', import.meta.url));
const orders = new Map([['order-7', 'Sample order'], ['order-8', null]]);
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
  if (url.pathname === '/discover') return send(200, discoveryHtml, 'text/html');
  if (url.pathname === '/api/discovery-mutations') return send(200, JSON.stringify({ count: discoveryMutations }));
  if (url.pathname === '/api/discovery') {
    res.setHeader('traceparent', '00-0123456789abcdef0123456789abcdef-0123456789abcdef-01');
    res.setHeader('set-cookie', 'sid=secret-canary; HttpOnly');
    return send(200, '{"order":{"displayName":null,"email":"canary@corp.invalid"},"items":[{"quantity":2}]}');
  }
  const route = /^\/(api\/)?orders\/(order-[78])$/.exec(url.pathname);
  if (!route) return send(404, '{}');
  if (!route[1]) return send(200, html, 'text/html');
  const id = route[2];
  const fault = url.searchParams.get('fault');
  if (fault === '401' || fault === '500') return send(Number(fault), '{"error":"Simulated failure"}');
  if (fault === 'malformed') return send(200, '{"id":');
  send(200, JSON.stringify({ id, status: 'ready', displayName: orders.get(id) }));
}).listen(43217, '127.0.0.1', () => console.log('http://127.0.0.1:43217/orders/order-7'));
