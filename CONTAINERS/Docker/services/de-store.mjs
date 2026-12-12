import { createServer } from 'node:http';
import { copyFileSync, existsSync, readFileSync } from 'node:fs';
import { logEvent, send, traceFrom } from './common.mjs';

const port = Number(process.env.PORT);
if (!existsSync(process.env.DATA_PATH)) copyFileSync(process.env.SEED_PATH, process.env.DATA_PATH);
const records = JSON.parse(readFileSync(process.env.DATA_PATH, 'utf8'));

createServer((req, res) => {
  if (req.url === '/health') return send(res, 200, { ready: true });
  const started = performance.now();
  const trace = traceFrom(req.headers);
  const match = /^\/records\/([^/?]+)$/.exec(req.url);
  const record = match ? records[decodeURIComponent(match[1])] : undefined;
  const status = record ? 200 : 404;
  send(res, status, record ?? { error: 'record_not_found' }, { traceparent: trace.traceparent });
  logEvent('de-store', trace.traceId, req.method + ' ' + req.url, status, started);
}).listen(port, '0.0.0.0');
