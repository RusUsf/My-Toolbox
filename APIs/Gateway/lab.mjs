import { createServer, request } from 'node:http';
import { generateKeyPairSync, createSign, createVerify, createPublicKey } from 'node:crypto';
import { readFile } from 'node:fs/promises';

const configUrl = new URL('./gateway.config.json', import.meta.url);
const json = (response, status, value) => {
  const body = JSON.stringify(value);
  response.writeHead(status, { 'content-type': 'application/json; charset=utf-8', 'content-length': Buffer.byteLength(body) });
  response.end(body);
};
const base64url = value => Buffer.from(value).toString('base64url');
const listen = (server, host, port) => new Promise((resolve, reject) => {
  server.once('error', reject);
  server.listen(port, host, () => {
    server.off('error', reject);
    resolve(`http://${host}:${server.address().port}`);
  });
});
const close = server => new Promise((resolve, reject) => server.close(error => error ? reject(error) : resolve()));

function getJson(url, timeoutMs = 1000) {
  return new Promise((resolve, reject) => {
    const req = request(url, { method: 'GET' }, response => {
      const chunks = [];
      response.on('data', chunk => chunks.push(chunk));
      response.on('end', () => {
        try {
          if (response.statusCode !== 200) throw new Error(`HTTP ${response.statusCode}`);
          resolve(JSON.parse(Buffer.concat(chunks).toString('utf8')));
        } catch (error) { reject(error); }
      });
    });
    req.setTimeout(timeoutMs, () => req.destroy(new Error('request timeout')));
    req.on('error', reject);
    req.end();
  });
}

function readBackend(url, headers, timeoutMs) {
  return new Promise((resolve, reject) => {
    let timedOut = false;
    const req = request(url, { method: 'GET', headers }, response => {
      const chunks = [];
      response.on('data', chunk => chunks.push(chunk));
      response.on('end', () => {
        try { resolve({ status: response.statusCode, body: JSON.parse(Buffer.concat(chunks).toString('utf8')) }); }
        catch (error) { reject(error); }
      });
    });
    const timer = setTimeout(() => {
      timedOut = true;
      req.destroy(new Error('gateway timeout'));
    }, timeoutMs);
    req.on('close', () => clearTimeout(timer));
    req.on('error', error => {
      clearTimeout(timer);
      error.gatewayTimeout = timedOut;
      reject(error);
    });
    req.end();
  });
}

function parseSegment(segment, name) {
  try {
    if (!/^[A-Za-z0-9_-]+$/.test(segment)) throw new Error();
    const value = JSON.parse(Buffer.from(segment, 'base64url').toString('utf8'));
    if (!value || Array.isArray(value) || typeof value !== 'object') throw new Error();
    return value;
  } catch { throw new Error(`invalid ${name}`); }
}

export async function startLab() {
  const config = JSON.parse(await readFile(configUrl, 'utf8'));
  const { privateKey, publicKey } = generateKeyPairSync('rsa', { modulusLength: 2048 });
  const kid = `lab-${Date.now().toString(36)}`;
  const jwk = { ...publicKey.export({ format: 'jwk' }), kid, use: 'sig', alg: 'RS256' };
  let issuer;
  let backendOrigin;

  const signToken = fixture => {
    const now = Math.floor(Date.now() / 1000);
    const header = { alg: 'RS256', kid: fixture === 'wrong-kid' ? 'unknown-lab-key' : kid, typ: 'JWT' };
    const payload = {
      iss: issuer,
      aud: fixture === 'wrong-aud' ? 'other-api' : config.validation.audience,
      sub: 'synthetic-user',
      scp: fixture === 'missing-permission' ? 'profile' : 'orders.read profile',
      roles: fixture === 'missing-permission' ? ['viewer'] : ['orders.read'],
      iat: now,
      nbf: now - 1,
      exp: fixture === 'expired' ? now - 60 : now + 300
    };
    const unsigned = `${base64url(JSON.stringify(header))}.${base64url(JSON.stringify(payload))}`;
    const signature = createSign('RSA-SHA256').update(unsigned).end().sign(privateKey).toString('base64url');
    return `${unsigned}.${signature}`;
  };

  const idp = createServer((req, res) => {
    const url = new URL(req.url, issuer);
    if (req.method === 'GET' && url.pathname === '/.well-known/openid-configuration') {
      return json(res, 200, { issuer, jwks_uri: `${issuer}/jwks.json`, token_endpoint: `${issuer}/token`, id_token_signing_alg_values_supported: ['RS256'] });
    }
    if (req.method === 'GET' && url.pathname === '/jwks.json') return json(res, 200, { keys: [jwk] });
    if (req.method === 'GET' && url.pathname === '/token') {
      const fixture = url.searchParams.get('fixture') || 'valid';
      if (!['valid', 'expired', 'wrong-aud', 'wrong-kid', 'missing-permission'].includes(fixture)) {
        return json(res, 400, { error: 'unknown_fixture' });
      }
      return json(res, 200, { access_token: signToken(fixture), token_type: 'Bearer', expires_in: fixture === 'expired' ? 0 : 300, fixture });
    }
    json(res, 404, { error: 'not_found' });
  });
  issuer = await listen(idp, config.listenHost, config.idpPort);

  const backend = createServer((req, res) => {
    const url = new URL(req.url, backendOrigin);
    if (req.method !== 'GET' || url.pathname !== '/orders/order-7') return json(res, 404, { error: 'not_found' });
    const delay = Math.min(Math.max(Number(url.searchParams.get('delayMs') || 0), 0), 2000);
    const reply = () => json(res, 200, {
      id: 'order-7', status: 'ready', displayName: 'Sample order', internalCost: 42,
      receivedHeaders: req.headers,
      receivedQuery: Object.fromEntries(url.searchParams)
    });
    if (delay) setTimeout(reply, delay); else reply();
  });
  backendOrigin = await listen(backend, config.listenHost, config.backendPort);

  async function authenticate(req) {
    const authorization = req.headers.authorization || '';
    if (!authorization.startsWith('Bearer ')) return { status: 401, error: 'missing_bearer_token' };
    const token = authorization.slice(7);
    const segments = token.split('.');
    if (segments.length !== 3 || segments.some(part => !part)) return { status: 401, error: 'malformed_token' };
    let header, payload;
    try { header = parseSegment(segments[0], 'header'); payload = parseSegment(segments[1], 'payload'); }
    catch { return { status: 401, error: 'malformed_token' }; }
    if (header.alg !== config.validation.algorithm) return { status: 401, error: 'invalid_algorithm' };
    let keys;
    try { keys = (await getJson(`${issuer}/jwks.json`)).keys; }
    catch { return { status: 401, error: 'jwks_unavailable' }; }
    const key = keys.find(candidate => candidate.kid === header.kid);
    if (!key) return { status: 401, error: 'unknown_kid' };
    try {
      const verifier = createVerify('RSA-SHA256').update(`${segments[0]}.${segments[1]}`).end();
      if (!verifier.verify(createPublicKey({ key, format: 'jwk' }), Buffer.from(segments[2], 'base64url'))) {
        return { status: 401, error: 'invalid_signature' };
      }
    } catch { return { status: 401, error: 'invalid_signature' }; }
    const now = Math.floor(Date.now() / 1000);
    const audience = Array.isArray(payload.aud) ? payload.aud : [payload.aud];
    if (payload.iss !== issuer || !audience.includes(config.validation.audience)) return { status: 401, error: 'invalid_claims' };
    if (typeof payload.exp !== 'number' || payload.exp <= now || (typeof payload.nbf === 'number' && payload.nbf > now)) {
      return { status: 401, error: 'token_not_active' };
    }
    const roles = Array.isArray(payload.roles) ? payload.roles : [];
    const scopes = typeof payload.scp === 'string' ? payload.scp.split(/\s+/) : [];
    if (!roles.includes(config.validation.requiredPermission) && !scopes.includes(config.validation.requiredPermission)) {
      return { status: 403, error: 'insufficient_permission' };
    }
    return { status: 200 };
  }

  const gateway = createServer(async (req, res) => {
    const url = new URL(req.url, 'http://gateway.invalid');
    const route = config.routes.find(candidate => candidate.path === url.pathname);
    if (req.method !== 'GET' || !route) return json(res, 404, { error: 'route_not_found' });
    const auth = await authenticate(req);
    if (auth.status !== 200) return json(res, auth.status, { error: auth.error });
    const upstreamUrl = new URL(route.backendPath, backendOrigin);
    for (const name of route.input_query_strings) if (url.searchParams.has(name)) upstreamUrl.searchParams.set(name, url.searchParams.get(name));
    const headers = {};
    for (const name of route.input_headers) if (req.headers[name]) headers[name] = req.headers[name];
    try {
      const upstream = await readBackend(upstreamUrl, headers, route.timeoutMs);
      if (upstream.status !== 200) return json(res, 502, { error: 'upstream_failure' });
      const shaped = {};
      for (const name of route.response_allowlist) if (Object.hasOwn(upstream.body, name)) shaped[name] = upstream.body[name];
      json(res, 200, shaped);
    } catch (error) {
      json(res, error.gatewayTimeout ? 504 : 502, { error: error.gatewayTimeout ? 'gateway_timeout' : 'upstream_unavailable' });
    }
  });
  const gatewayOrigin = await listen(gateway, config.listenHost, config.gatewayPort);

  return {
    origins: { issuer, backend: backendOrigin, gateway: gatewayOrigin },
    async stop() { await Promise.all([close(gateway), close(backend), close(idp)]); }
  };
}
