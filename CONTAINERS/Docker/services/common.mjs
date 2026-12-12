import { randomBytes } from 'node:crypto';

export function traceFrom(headers) {
  const incoming = headers.traceparent ?? '';
  const match = incoming.match(/^[\da-f]{2}-([\da-f]{32})-[\da-f]{16}-[\da-f]{2}$/i);
  const traceId = match?.[1].toLowerCase() ?? randomBytes(16).toString('hex');
  return { traceId, traceparent: `00-${traceId}-${randomBytes(8).toString('hex')}-01` };
}

export function logEvent(service, traceId, operation, status, started) {
  console.log(JSON.stringify({
    at: new Date().toISOString(), service, traceId, operation, status,
    durationMs: Math.max(0, Math.round(performance.now() - started))
  }));
}

export function send(res, status, value, headers = {}) {
  const body = typeof value === 'string' ? value : JSON.stringify(value);
  res.writeHead(status, { 'content-type': 'application/json; charset=utf-8', 'cache-control': 'no-store', ...headers });
  res.end(body);
}
