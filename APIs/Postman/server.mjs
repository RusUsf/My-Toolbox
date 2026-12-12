import { createServer } from 'node:http';
import { readFileSync } from 'node:fs';
const spec = readFileSync(new URL('./openapi.json', import.meta.url));
const server = createServer((req, res) => {
  const url = new URL(req.url, 'http://localhost');
  if (req.method === 'POST' && url.pathname === '/echo') {
    let body = '';
    req.setEncoding('utf8');
    req.on('data', chunk => {
      body += chunk;
      if (body.length > 65536) req.destroy();
    });
    req.on('end', () => {
      res.setHeader('Content-Type', 'application/json');
      try {
        res.end(JSON.stringify({
          label: url.searchParams.get('label'),
          marker: req.headers['x-lab-marker'],
          contentType: req.headers['content-type'],
          body: JSON.parse(body)
        }));
      } catch {
        res.writeHead(400).end('{"error":"Expected JSON"}');
      }
    });
    return;
  }
  const found = req.method === 'GET' && ['/ping','/openapi.json'].includes(req.url);
  res.writeHead(found ? 200 : 404, { 'Content-Type': 'application/json' });
  res.end(!found ? '{"error":"unknown route"}' : req.url === '/ping' ? '{"ok":true}' : spec);
});
server.listen(Number(process.argv[2] ?? 43127), '127.0.0.1', () => {
  const base = 'http://127.0.0.1:' + server.address().port;
  console.log(base + '/openapi.json');
  process.send?.(base);
});
