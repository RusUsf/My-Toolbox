# Spec-first OpenAPI — can Data API and BFF teams deliver independently?

This zero-dependency loopback lab gives the Data API ownership of canonical fields and the BFF ownership of a smaller UI view. A successful run proves the JSON contracts, generated consumer, mock, provider wires, BFF shaping, and staggered v1.1 rollout agree for synthetic `order-7` and `order-8`; it does not prove an enterprise generator, deployed service, gateway, or CI policy.

## Step 0 — Recon

From the repository root, inspect only this lab. It requires Node 20+ and PowerShell 7 and performs no install.

```powershell
pwsh -NoProfile -File ./FUNDAMENTALS/Get-Preflight.ps1 -Path ./APIs/OpenAPI -Require pwsh,node
node --version
Get-ChildItem ./APIs/OpenAPI -File
```

Expect exit 0 and the three `.openapi.json` contracts. The v1.0/v1.1 Data API documents are intentionally distinct from the BFF view document. There is no package manifest, remote call, credential, YAML parser, or persistent listener. JSON enables native `JSON.parse`; enterprise CLIs can apply the same policy to JSON or YAML.

## Seven-step loop

1. **Discover** — run Step 0; inspect `orders-data.openapi.json`, `orders-data.v1_1.openapi.json`, and `orders-bff.openapi.json`.
2. **Understand** — Data API owns domain status, cost, nullability, correlation and RFC 9457 errors; BFF owns labels, `isExpedited`, and the privacy boundary.
3. **Interact** — run `node ./APIs/OpenAPI/server.mjs --provider=mock`; use the printed ephemeral loopback origins only.
4. **Practice** — call the mock before provider code, then restart with `--provider=v1.0` or `--provider=v1.1` to rehearse integration and rollout.
5. **Verify** — run `node ./APIs/OpenAPI/test.mjs`; inspect the fresh structured summary, including negative cases.
6. **Automate** — run `pwsh -NoProfile -Command "& ./tests/Test-Examples.ps1 -Suite Core,OpenAPI,Playwright"` while iterating and `-All` once at the end.
7. **Transfer** — export the target repository's deployed contract, use its approved CLIs, and retain sanitized diffs and test summaries in its authorized workspace.

## Contracts and parallel tracks

`orders-data.openapi.json` requires `id`, `status`, nullable `displayName`, and `internalCost`; it documents correlation input and `application/problem+json` for 400/401/403/404/500. v1.1 adds optional `fulfillmentTier`, the open-enum value `expedited`, and a list endpoint. `orders-bff.openapi.json` exposes only `id`, nullable `displayName`, `statusLabel`, and `isExpedited`.

Track A starts a spec-enforcing Data API mock so the generated BFF client can ship its mapping and 400/404 handling before provider handlers exist. Track B swaps in v1.0 or v1.1 provider fixtures. The v1.0 client maps known enum values and preserves an unknown raw value while normalizing it to `unknown_future_value`, so a v1.1-first deployment returns a safe BFF response rather than a deserialization 500.

```powershell
node ./APIs/OpenAPI/generate-client.mjs
node ./APIs/OpenAPI/server.mjs --provider=mock
# In a second shell, substitute the printed BFF origin:
Invoke-RestMethod 'http://127.0.0.1:<ephemeral>/api/orders/order-7' -NoProxy
```

Generated client and summary files stay under ignored `APIs/OpenAPI/output/`. Stop the manual server with Ctrl+C. All listeners use `127.0.0.1` and ephemeral ports.

## Enterprise work stack Rosetta table

| Synthetic lab action | Approved work equivalent | Gate or observation |
| --- | --- | --- |
| `lintSpec` / `node ./APIs/OpenAPI/test.mjs` | Spectral or Redocly CLI | Operation IDs, typed objects, explicit nullability and RFC 9457 media/schema rules |
| `diffSpecs` | `oasdiff` | Fail breaking request/response changes; review additive and open-enum changes |
| Checked-in provider JSON | `Microsoft.AspNetCore.OpenApi` or Swashbuckle CLI `dotnet swagger tofile` | Export after build and compare to the reviewed contract in CI |
| `generate-client.mjs` for the BFF | Microsoft Kiota; NSwag or Refitter for .NET; `openapi-typescript` + `openapi-fetch` or Orval for TypeScript | Generate consumer HTTP code from the accepted upstream contract; review generator version and diff |
| DTO/interface boundary in the provider | Interface/DTO-only generation, or idiomatic C# plus CI OpenAPI snapshot diff | Keep framework plumbing idiomatic while preventing provider drift |
| Spec-powered loopback mock | Stoplight Prism | BFF exercises documented requests, responses and errors before provider implementation |
| Shared `validateExchange` + Playwright route wrapper | Playwright response assertions plus enterprise schema validator | Live browser wire and mocks conform to the same browser-facing contract |

Confirm each CLI's installed help and pinned version in the target checkout. Do not infer flags from this table. YAML has governance parity in those tools, but this lab uses JSON to remain dependency-free.

## Triage

| Observation | Boundary to inspect | Cross-check |
| --- | --- | --- |
| Lint rule ID | Contract authoring | Follow the issue location; distinguish missing media type from a malformed `ProblemDetails` schema. |
| Breaking diff | Producer/consumer compatibility | Identify request versus response direction and whether open-enum tolerance was explicitly declared. |
| Mock returns 400 | BFF request construction | Compare path/header/query requirements; the lab requires `x-correlation-id`. |
| Provider response fails validation | Handler/serializer drift | Compare status, media type, required keys, nullability, type, enum, and extra keys. |
| BFF returns 500 | Upstream transport or contract | Call the provider directly with the same synthetic ID and validate its wire before inspecting mapping. |
| Old BFF fails against v1.1 | Closed enum or strict unknown-field handling | Verify raw enum preservation and run the old-consumer/new-provider deployment cell. |
| No HTTP response | Listener, port or proxy | Use the exact printed loopback origin; distinguish transport failure from an HTTP problem response. |

## Verification

```powershell
node ./APIs/OpenAPI/test.mjs
Get-Content ./APIs/OpenAPI/output/openapi-test-summary.json -Raw | ConvertFrom-Json -Depth 100
pwsh -NoProfile -Command "& ./tests/Test-Examples.ps1 -Suite Core,OpenAPI,Playwright"
```

The Node runner exits nonzero on any case failure. The repository harness requires a fresh summary, at least 14 cases, and zero failures. Current coverage includes valid and defective linting, additive and breaking diffs, fresh generation, spec-mock requests, provider 200/400/404 conformance, deliberate wire drift, BFF privacy, and old-BFF/new-Data-API rollout. Evidence status: **Tested locally** with synthetic fixtures. Spectral, Redocly, `oasdiff`, .NET exports, Kiota, NSwag, Refitter, TypeScript generators, Orval, Prism, authentication, TLS, gateway behavior, and deployed CI remain untested enterprise equivalents.
