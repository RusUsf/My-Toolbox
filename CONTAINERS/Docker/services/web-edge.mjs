import { createServer } from 'node:http';
import { logEvent, send, traceFrom } from './common.mjs';

const port = Number(process.env.PORT);
const html = `<!doctype html><title>Compose order flow</title><h1>Loading</h1><p role="status"></p>
<script type="module">const r=await fetch('/api/app/orders/order-7');const o=await r.json();document.querySelector('h1').textContent=o.displayName??o.id;document.querySelector('[role=status]').textContent=o.status;</script>`;

createServer(async (req, res) => {
  if (req.url === '/health') return send(res, 200, { ready: true });
  if (req.method === 'GET' && req.url === '/orders/order-7') {
    res.writeHead(200, { 'content-type': 'text/html; charset=utf-8', 'cache-control': 'no-store' });
    return res.end(html);
  }
  const started = performance.now();
  const trace = traceFrom(req.headers);
  const match = /^\/api\/app\/orders\/([^/?]+)$/.exec(req.url);
  if (!match || req.method !== 'GET') {
    send(res, 404, { error: 'route_not_found' }, { traceparent: trace.traceparent });
    return logEvent('web-edge', trace.traceId, req.method + ' ' + req.url, 404, started);
  }
  try {
    const upstream = await fetch(`${process.env.APP_API_URL}/orders/${encodeURIComponent(match[1])}`, {
      headers: { traceparent: trace.traceparent }
    });
    const body = await upstream.text();
    send(res, upstream.status, body, { traceparent: trace.traceparent });
    logEvent('web-edge', trace.traceId, req.method + ' ' + req.url, upstream.status, started);
  } catch {
    send(res, 502, { error: 'app_api_unavailable' }, { traceparent: trace.traceparent });
    logEvent('web-edge', trace.traceId, req.method + ' ' + req.url, 502, started);
  }
}).listen(port, '0.0.0.0');
