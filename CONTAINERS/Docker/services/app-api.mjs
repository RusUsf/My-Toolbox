import { createServer } from 'node:http';
import { logEvent, send, traceFrom } from './common.mjs';

const port = Number(process.env.PORT);
createServer(async (req, res) => {
  if (req.url === '/health') return send(res, 200, { ready: true });
  const started = performance.now();
  const trace = traceFrom(req.headers);
  const match = /^\/orders\/([^/?]+)$/.exec(req.url);
  if (!match || req.method !== 'GET') {
    send(res, 404, { error: 'route_not_found' }, { traceparent: trace.traceparent });
    return logEvent('app-api', trace.traceId, req.method + ' ' + req.url, 404, started);
  }
  try {
    const upstream = await fetch(`${process.env.DATA_API_URL}/domain/orders/${encodeURIComponent(match[1])}`, {
      headers: { traceparent: trace.traceparent }
    });
    const source = await upstream.json();
    const body = upstream.ok ? {
      id: source.id, status: source.status, displayName: source.display_name
    } : { error: source.error };
    send(res, upstream.status, body, { traceparent: trace.traceparent });
    logEvent('app-api', trace.traceId, req.method + ' ' + req.url, upstream.status, started);
  } catch {
    send(res, 502, { error: 'data_api_unavailable' }, { traceparent: trace.traceparent });
    logEvent('app-api', trace.traceId, req.method + ' ' + req.url, 502, started);
  }
}).listen(port, '0.0.0.0');
