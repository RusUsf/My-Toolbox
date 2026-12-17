# Spec-first parallel Data API, BFF and UI delivery

**Question** Can three teams build concurrently and still deploy old/new combinations safely? Use the [OpenAPI lab](../APIs/OpenAPI/README.md) for synthetic mechanics and [field recipe](add-response-field.md) for boundary evidence. Keep workplace contracts and payloads in their authorized repositories.

## 1. Contract PR first — Day 0 handshake

Open a contract-only PR before handlers or UI mocks. Name the producer and each consumer, version the reviewed artifact, and agree on observable examples.

- Separate the canonical resource from BFF view ownership. The Data API owns domain truth; the BFF owns UI labels, aggregation, omission and privacy.
- Make required presence and nullability independent decisions. Include named, null, absent-source and not-found examples.
- Define pagination envelope, cursor stability, ordering, limits and empty-page behavior before a list endpoint ships.
- Use RFC 9457 `application/problem+json`; agree on safe `type`, `title`, `status`, `detail` and trace identifier semantics.
- Propagate W3C `traceparent` and an agreed `x-correlation-id`; do not overload either with identity or business data.
- For retryable writes, define idempotency key scope, retention, conflict behavior and replayed-response semantics.
- Treat response enums as open at consumer boundaries: generated clients preserve the raw value and map unknown values to a safe fallback. Producers still document additions.
- Record authentication/authorization outcomes, content types, examples, deprecation window, owners, and the compatibility gate. Contract approval unblocks implementation; it is not proof of implementation.

## 2. Asymmetric code generation rules

The BFF should generate 100% of upstream HTTP plumbing from the accepted contract: request construction, serialization, status/media handling and models. Use the target's approved Kiota, NSwag, Refitter, or `openapi-typescript` workflow and pin its version. Keep business mapping and fallback behavior outside generated files.

The .NET provider has a different constraint: idiomatic handlers, validation, DI and framework behavior matter. Choose either interface/DTO-only generation or handwritten idiomatic C# locked by an exported OpenAPI snapshot and `oasdiff` CI gate. Do not generate a server framework merely to claim symmetry. In both approaches, provider conformance tests validate actual wire responses against the reviewed contract.

## 3. Day-1 parallel execution

| Owner | Starts from | Builds in parallel | Required proof before integration |
| --- | --- | --- | --- |
| Data API | Accepted canonical contract | Handler, authorization, mapping, serializer, RFC 9457 errors | Exported spec has no breaking drift; live 2xx/4xx/5xx fixtures validate |
| BFF | Generated upstream client + Prism/spec mock | Orchestration, privacy allowlist, view mapping, unknown-enum fallback | Requests satisfy the mock; shaped responses match the distinct BFF contract |
| UI | BFF contract + schema-checked `page.route` helper | Rendering, null fallback, loading and error states | Every fulfilled mock validates first; impossible/stale mocks fail deterministically |

Use synthetic shared examples such as `order-7` and nullable `order-8`. Keep a mock failure case—missing required header, wrong type, or undocumented status—so a permissive mock cannot silently replace the contract. Once provider code exists, rerun the same BFF suite against the real loopback/test host and retain structured results.

## 4. Expand-and-contract and staggered rollout

Add before consuming; consume before requiring; stop producing only after telemetry and consumer-owner confirmation. A new optional response field is an expansion. A renamed or removed field needs a deprecation window or `/v2`. Request requirements are usually introduced as optional first, then adopted, then enforced only after all callers migrate.

| Deployment cell | Expected proof | Blocks rollout when |
| --- | --- | --- |
| Old BFF + old Data API | Baseline behavior and errors remain green | Baseline is already unstable or evidence is stale |
| Old BFF + new Data API | Extra fields are ignored; unknown enum becomes a safe fallback with raw value preserved | Closed deserializer, strict extra-field rejection, or unknown enum causes 500 |
| New BFF + old Data API | New client does not require fields/endpoints the old provider lacks | New request parameter/property is required or mapping assumes new response presence |
| New BFF + new Data API | New behavior, privacy boundary and observability pass end to end | Contract, wire, BFF view, or UI disagree |

Before contraction, search known consumers, review gateway transformations and caches, check usage telemetry for the full agreed window, and get owner sign-off. Remove a deprecated field only after every cell is green and rollback remains possible. Introduce `/v2` when semantics, required inputs, representation, or authorization cannot be evolved compatibly.

Report observed contract diff, provider conformance, BFF mock/real runs, Playwright contract checks, and all four deployment cells separately. List untested consumers and enterprise tools as risks rather than implying local fixture coverage proves deployment safety.
