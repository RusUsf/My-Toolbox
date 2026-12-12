import { request } from 'node:http';
import { mkdir, writeFile } from 'node:fs/promises';
import { startLab } from './lab.mjs';

function call(url, { token, headers = {} } = {}) {
  return new Promise((resolve, reject) => {
    const req = request(url, { method: 'GET', headers: { ...headers, ...(token ? { authorization: `Bearer ${token}` } : {}) } }, response => {
      const chunks = [];
      response.on('data', chunk => chunks.push(chunk));
      response.on('end', () => {
        const text = Buffer.concat(chunks).toString('utf8');
        try { resolve({ status: response.statusCode, body: JSON.parse(text) }); }
        catch { reject(new Error(`Non-JSON response from ${new URL(url).pathname}`)); }
      });
    });
    req.setTimeout(3000, () => req.destroy(new Error('test request timeout')));
    req.on('error', reject);
    req.end();
  });
}

const artifactUrl = new URL('./output/gateway-test-summary.json', import.meta.url);
const summary = {
  schemaVersion: 1,
  startedAtUtc: new Date().toISOString(),
  environment: { node: process.version, platform: process.platform, networkScope: 'IPv4 loopback only' },
  command: 'node ./APIs/Gateway/test.mjs',
  cases: []
};
let lab;
let failure;

function check(name, condition, observed) {
  if (!condition) throw new Error(`${name}: ${observed}`);
  summary.cases.push({ name, status: 'passed', observed });
}

try {
  lab = await startLab();
  const { issuer, backend, gateway } = lab.origins;
  const discovery = await call(`${issuer}/.well-known/openid-configuration`);
  check('OIDC discovery', discovery.status === 200 && discovery.body.issuer === issuer && discovery.body.jwks_uri === `${issuer}/jwks.json`, `HTTP ${discovery.status}`);
  const jwks = await call(`${issuer}/jwks.json`);
  check('JWKS publishes one RS256 key', jwks.status === 200 && jwks.body.keys?.length === 1 && jwks.body.keys[0].alg === 'RS256' && jwks.body.keys[0].kid, `HTTP ${jwks.status}, keys ${jwks.body.keys?.length ?? 0}`);

  const token = async fixture => (await call(`${issuer}/token?fixture=${encodeURIComponent(fixture)}`)).body.access_token;
  const valid = await token('valid');
  const direct = await call(`${backend}/orders/order-7`);
  check('Backend exposes new and internal fields', direct.status === 200 && direct.body.displayName === 'Sample order' && direct.body.internalCost === 42, `HTTP ${direct.status}`);

  const v1 = await call(`${gateway}/v1/orders/order-7`, { token: valid });
  check('v1 strips displayName and internalCost', v1.status === 200 && !Object.hasOwn(v1.body, 'displayName') && !Object.hasOwn(v1.body, 'internalCost') && v1.body.id === 'order-7', `HTTP ${v1.status}`);
  const v2 = await call(`${gateway}/v2/orders/order-7`, { token: valid });
  check('v2 exposes displayName but hides internalCost', v2.status === 200 && v2.body.displayName === 'Sample order' && !Object.hasOwn(v2.body, 'internalCost'), `HTTP ${v2.status}`);

  const missing = await call(`${gateway}/v2/orders/order-7`);
  check('Missing token is 401', missing.status === 401 && missing.body.error === 'missing_bearer_token', `HTTP ${missing.status}`);
  for (const [fixture, expectedError] of [['expired', 'token_not_active'], ['wrong-aud', 'invalid_claims'], ['wrong-kid', 'unknown_kid']]) {
    const result = await call(`${gateway}/v2/orders/order-7`, { token: await token(fixture) });
    check(`${fixture} token is 401`, result.status === 401 && result.body.error === expectedError, `HTTP ${result.status}, ${result.body.error}`);
  }
  const tokenParts = valid.split('.');
  const alteredSignature = Buffer.from(tokenParts[2], 'base64url');
  alteredSignature[0] ^= 0x01;
  const tampered = `${tokenParts[0]}.${tokenParts[1]}.${alteredSignature.toString('base64url')}`;
  const badSignature = await call(`${gateway}/v2/orders/order-7`, { token: tampered });
  check('Invalid signature is 401', badSignature.status === 401 && badSignature.body.error === 'invalid_signature', `HTTP ${badSignature.status}, ${badSignature.body.error}`);
  const forbidden = await call(`${gateway}/v2/orders/order-7`, { token: await token('missing-permission') });
  check('Missing role and scope is 403', forbidden.status === 403 && forbidden.body.error === 'insufficient_permission', `HTTP ${forbidden.status}`);

  const filtered = await call(`${gateway}/v2/orders/order-7?view=summary&privateFilter=cost`, {
    token: valid,
    headers: { 'x-correlation-id': 'synthetic-42', 'x-private-filter': 'blocked' }
  });
  check('Input allowlists drop unlisted query and header', filtered.status === 200 && filtered.body.receivedQuery.view === 'summary' &&
    !Object.hasOwn(filtered.body.receivedQuery, 'privateFilter') && filtered.body.receivedHeaders['x-correlation-id'] === 'synthetic-42' &&
    !Object.hasOwn(filtered.body.receivedHeaders, 'x-private-filter'), `HTTP ${filtered.status}`);

  const timeout = await call(`${gateway}/v2/orders/order-7?delayMs=300`, { token: valid });
  check('Slow upstream is 504', timeout.status === 504 && timeout.body.error === 'gateway_timeout', `HTTP ${timeout.status}, ${timeout.body.error}`);
} catch (error) {
  failure = error;
  summary.cases.push({ name: 'test runner', status: 'failed', observed: error.message });
} finally {
  if (lab) await lab.stop();
  summary.finishedAtUtc = new Date().toISOString();
  summary.counts = {
    total: summary.cases.length,
    passed: summary.cases.filter(item => item.status === 'passed').length,
    failed: summary.cases.filter(item => item.status === 'failed').length
  };
  await mkdir(new URL('./output/', import.meta.url), { recursive: true });
  await writeFile(artifactUrl, `${JSON.stringify(summary, null, 2)}\n`, 'utf8');
}

console.log(JSON.stringify({ artifact: 'APIs/Gateway/output/gateway-test-summary.json', ...summary.counts }));
if (failure) throw failure;
