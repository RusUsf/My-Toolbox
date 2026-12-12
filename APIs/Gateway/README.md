# OIDC/JWT/JWKS + declarative API gateway — where did trust or data shaping fail?

This loopback-only lab models three owners: an identity provider publishes discovery metadata and an ephemeral RS256 key, an upstream API owns the complete order representation, and a gateway owns authentication, authorization, input forwarding, timeouts, and the public response shape. A successful run proves these synthetic boundaries behave as configured; it does not prove a workplace IdP, KrakenD build, plugin, network path, or deployment matches them.

## Step 0 — recon

From the repository root, inspect the smallest target and require only the runtimes used here. This is read-only and performs no install.

```powershell
pwsh -NoProfile -File ./FUNDAMENTALS/Get-Preflight.ps1 -Path ./APIs/Gateway -Require pwsh,node
$LASTEXITCODE
node --version
```

Expect exit 0, PowerShell 7+, and a current Node runtime. The entrypoints are `server.mjs` for practice and `test.mjs` for verification. There is no `package.json`, lockfile, external dependency, credential, or remote network requirement. All listeners bind to IPv4 loopback on ephemeral ports; each run generates a new in-memory RSA keypair and `kid`.

## Seven-step loop

1. **Discover** — run Step 0 and inspect `gateway.config.json`, the executable source of routes, claim policy, allowlists, and timeouts.
2. **Understand** — separate IdP key/claim trust, gateway policy and shaping, and backend field ownership. Use the Rosetta table below.
3. **Interact** — start `node ./APIs/Gateway/server.mjs`; copy only its synthetic loopback origins. In another shell, use `Invoke-RestMethod` against discovery or JWKS. Stop with Ctrl+C.
4. **Practice** — obtain a disposable token from `/token?fixture=valid` and call `/v1/orders/order-7` and `/v2/orders/order-7`. Never substitute workplace tokens into this lab.
5. **Verify** — run `node ./APIs/Gateway/test.mjs` for positive, negative, shaping, and timeout cases.
6. **Automate** — run the repository suite with `pwsh -NoProfile -File ./tests/Test-Examples.ps1 -All`; it checks a fresh JSON artifact and nonzero exit status.
7. **Transfer** — in an approved work environment, match issuer, audience, route, method, deployed revision, filters, and time window. Retain a sanitized summary, not tokens or raw corporate payloads.

## Setup and discovery

The native config is [`gateway.config.json`](gateway.config.json). [`krakend.json`](krakend.json) is a KrakenD v3 reference showing the analogous endpoint, JWK validator, audience/role policy, `input_headers`, `input_query_strings`, backend allowlist, and timeout. Replace its port placeholders only in a disposable copy. KrakenD distributions and auth components can differ; validate with the approved deployment's native check command. The executable lab accepts `orders.read` in either `roles` or space-delimited `scp`; the stock reference demonstrates `roles_key`, so a composite roles-or-scope policy may require the workplace team's supported configuration or extension.

### Work Portal / UI ↔ CLI Rosetta table

| Portal or UI observation and scope | PowerShell / HTTP equivalent | Object to inspect | Expected result and limits |
| --- | --- | --- | --- |
| IdP app registration: API identifier / audience | Decode locally: `./FUNDAMENTALS/Read-Jwt.ps1 -Token $token` | `Aud` | Must equal the gateway's configured audience. Decode does not validate trust. |
| IdP tenant or authorization server issuer | `Invoke-RestMethod "$issuer/.well-known/openid-configuration"` | `issuer` | Exact string match, including scheme/path. Use only an approved URI. |
| Signing keys / key rotation page | `Invoke-RestMethod $metadata.jwks_uri` | `keys[].kid`, `alg`, `use` | The token `kid` must resolve to an allowed signing key. Do not dump the token beside it. |
| App roles / API scopes assignment | Inspect sanitized `Roles` / `Scp` from `Read-Jwt.ps1` | `roles`, `scp` | Possession of a valid token is distinct from `orders.read` authorization. |
| KrakenD endpoint designer | `Get-Content ./APIs/Gateway/krakend.json -Raw | ConvertFrom-Json -Depth 100` | `endpoints[].endpoint`, `method`, `backend` | This file is a reference, not a deployed-config query. Match the deployed revision. |
| KrakenD request forwarding controls | Inspect `input_headers` and `input_query_strings` | exact allowlist entries | Missing entries are intentionally dropped before the backend. Header names are case-insensitive on HTTP. |
| KrakenD response mapping / allowlist | Compare v1 and v2 `backend[].allow` / lab `response_allowlist` | public response keys | A backend field can exist and still disappear at the gateway. |
| Gateway timeout setting / dashboard error | Inspect route `timeoutMs`; replay the same bounded request | HTTP status and elapsed time | A single synthetic 504 proves the configured deadline branch only, not production latency. |

## Reproduce safely

Start the lab and keep the returned origins in the same authorized local session:

```powershell
node ./APIs/Gateway/server.mjs
```

The `/token` helper deliberately returns raw synthetic credentials for fixtures `valid`, `expired`, `wrong-aud`, `wrong-kid`, and `missing-permission`. It is loopback-only and for this disposable lab. Do not save or share its response. Prefer the automated test, whose artifact contains no token.

For offline workplace diagnosis, pass an approved token directly to the inspector and retain only selected output:

```powershell
$claims = ./FUNDAMENTALS/Read-Jwt.ps1 -Token (Read-Host 'JWT')
$claims | Select-Object Alg,Kid,Typ,Iss,Aud,Scp,Roles,ExpUtc,IsExpired | ConvertTo-Json -Depth 5
```

`Read-Jwt.ps1` makes zero network calls and does not validate the signature. Query discovery and JWKS separately only from the authorized environment. Distinguish an empty JWKS/result from transport failure, HTTP denial, malformed JSON, or a `kid` miss.

## Triage

| Observation | Boundary to check first | Cross-check |
| --- | --- | --- |
| `401` | Missing bearer token, malformed token, expiry/not-before, issuer/audience, `alg`, signature, or unknown `kid` | Decode offline; then independently compare discovery issuer and JWKS `kid`. Never infer validity from decode alone. |
| `403` | Signature and core claims passed, but required role/scope did not | Compare the route's permission policy with the sanitized `roles`/`scp` claims and assignment portal. |
| `200`, field missing | Gateway response allowlist versus backend representation | Call the authorized backend and gateway with equivalent scope. Here v1 hides `displayName`; v2 exposes it; both hide `internalCost`. |
| `200`, filter ignored | Query/header absent from `input_query_strings` or `input_headers` | Check backend echo/logs with the same request. The lab drops `privateFilter` and `x-private-filter`. |
| `504` | Gateway deadline elapsed before upstream completed | Compare configured timeout and a bounded direct-backend timing sample; do not treat one sample as a performance conclusion. |
| No HTTP response | Listener, DNS, proxy, TLS, firewall, or route to host | Establish transport reachability before claim or payload analysis. |

## Verification and evidence

```powershell
node ./APIs/Gateway/test.mjs
Get-Content ./APIs/Gateway/output/gateway-test-summary.json -Raw | ConvertFrom-Json -Depth 20
pwsh -NoProfile -File ./tests/Test-Examples.ps1 -All
```

The Node runner exits nonzero on failure and writes a fresh, ignored `output/gateway-test-summary.json`. A complete local run currently contains 13 cases: discovery, JWKS, direct backend fields, v1/v2 response shaping, five authentication failures, authorization failure, input filtering, and timeout. The repository suite checks freshness, counts, and failure status rather than scraping a console table.

Evidence status: **Tested locally** with synthetic data. Unsupported/unverified equivalents include a real IdP portal, key rotation race, revocation, KrakenD binary/config validation, TLS, caches, multiple backends, production networking, and deployed logs. From a clean repository clone:

```powershell
pwsh -NoProfile -File ./tests/Test-Examples.ps1 -All
```

Authoritative KrakenD references: [JWT validation](https://www.krakend.io/docs/authorization/jwt-validation/), [endpoint input filtering and timeout](https://www.krakend.io/docs/endpoints/), and [backend response allowlists](https://www.krakend.io/docs/backends/data-manipulation/).
