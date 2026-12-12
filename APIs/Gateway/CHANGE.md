# Offline JWT inspector and synthetic IdP/gateway lab

## Stakeholder summary

Previously this toolkit had no bounded IdP/JWKS/gateway fixture and the response-field recipe could not demonstrate gateway allowlist loss. Now a local JWT decoder and zero-dependency loopback lab reproduce trust, authorization, request forwarding, response shaping, and timeout outcomes. Core and full local regressions passed. Real IdP, KrakenD binary, TLS, workplace configuration, and production networking remain untested and belong to their authorized owners.

## Reproduction record

Question and acceptance criteria: distinguish token trust/policy failures from gateway shaping failures without leaking raw tokens • environment: Windows, PowerShell 7.6.10, Node v25.2.1, synthetic loopback only • fixture: ephemeral RS256 key and `order-7` • routes: `/v1/orders/order-7` and `/v2/orders/order-7` • owners: synthetic IdP, backend, and gateway in this module; workplace ownership unknown.

| Evidence | Before | After |
| --- | --- | --- |
| UTC, commit, deployed build, flags | 2026-12-12; working tree; no deployment | 2026-12-12; working tree; ephemeral ports/keys; no flags or deployment |
| Schema and gateway mapping | No IdP/gateway module | Declarative native config plus KrakenD v3 reference; v1 omits and v2 allows `displayName` |
| HTTP status and sanitized body | Not available | 13/13 sanitized gateway cases; artifact under ignored `APIs/Gateway/output/` |
| UI text and screenshot | Not in module scope | Existing Playwright suite passed 5/5; no new screenshot |
| Logs, errors and timing sample size | Core baseline passed 2 PASS groups | Timeout branch passed one bounded synthetic case; not performance evidence |

## Checks

| Check | Expected | Observed and evidence | Status |
| --- | --- | --- | --- |
| Baseline suite | Existing examples remain green | `pwsh -NoProfile -File ./tests/Test-Examples.ps1`: 2 PASS groups, exit 0 | Passed |
| Red test and failure reason | Negative signature case cannot authenticate | First `-All` exposed a fixture defect: changing a Base64URL padding character could preserve signature bytes and returned 200 | Passed |
| Green handler and serialized response | Trust and shaping outcomes match policy | Byte-level signature tamper; gateway runner passed 13/13 and repeated 65/65 across five keypairs | Passed |
| Full regression suite | Included labs have no failures | Core 3 PASS groups; Playwright 5/5; Gateway 13/13; HospitalLab TRX 4/4; HospitalLab HTTP 28 requests/52 assertions | Passed |
| IdP discovery and JWKS | Issuer and one RS256 `kid` agree | Two gateway artifact cases passed | Passed |
| Source and gateway | Backend owns both fields; versions shape safely | Direct backend contains `displayName` and `internalCost`; v1 hides both; v2 exposes only `displayName` | Passed |
| Old client with new API | v1 remains limited | Synthetic v1 contract passed; no real old client tested | Passed |
| New client with old API | Missing field remains diagnosable | v1 missing-field behavior passed; no real UI-to-v1 integration tested | Passed |

Unknown consumers: all workplace callers and automation. Rollout condition: validate the target repository's native config and CI in its approved sandbox. Rollback: remove the optional sparse module and its test branch; no external state was created. Decision: retain as a synthetic training and troubleshooting fixture only.
