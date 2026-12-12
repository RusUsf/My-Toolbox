import { createServer } from 'node:http';
import { logEvent, send, traceFrom } from './common.mjs';

const port = Number(process.env.PORT);
createServer(async (req, res) => {
  if (req.url === '/health') return send(res, 200, { ready: true });
  const started = performance.now();
  const trace = traceFrom(req.headers);
  const match = /^\/domain\/orders\/([^/?]+)$/.exec(req.url);
  if (!match || req.method !== 'GET') {
    send(res, 404, { error: 'route_not_found' }, { traceparent: trace.traceparent });
    return logEvent('data-api', trace.traceId, req.method + ' ' + req.url, 404, started);
  }
  try {
    const upstream = await fetch(`${process.env.DE_STORE_URL}/records/${encodeURIComponent(match[1])}`, {
      headers: { traceparent: trace.traceparent }
    });
    const body = await upstream.text();
    send(res, upstream.status, body, { traceparent: trace.traceparent });
    logEvent('data-api', trace.traceId, req.method + ' ' + req.url, upstream.status, started);
  } catch {
    send(res, 502, { error: 'de_store_unavailable' }, { traceparent: trace.traceparent });
    logEvent('data-api', trace.traceId, req.method + ' ' + req.url, 502, started);
  }
}).listen(port, '0.0.0.0');
