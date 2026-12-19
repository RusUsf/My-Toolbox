# Learning roadmap

Work across technologies in passes. First get comfortable finding and interpreting evidence. Return for changes and automation after you can reproduce the same observation independently. The list below is a backlog. The [index](README.md) links to available guides.

Named products are example adapters. Discover the target stack and use its approved equivalents. Follow [Step 0 and the seven-step loop](TEMPLATES/technology.md) for each topic. Compare UI and CLI observations using the same identity, time window and filters, and record any gaps.

## First pass

Practice [Grafana panel inspection](OBSERVABILITY/Grafana/README.md), then [replay a Grafana query with gcx](OBSERVABILITY/Grafana/CLI.md). Compare one approved work panel only after confirming access to its actual backend.

1. **Start with one request.** Use [structured logs](OBSERVABILITY/Request-Logs/README.md) to practice PowerShell objects, JSON, filtering, UTC windows and correlation. Next compare a Grafana panel with its actual data source query. Record the selected variables, time range and transformations.
2. **Explore observability.** For example, compare Grafana and OpenSearch views. Identify which backends are present before choosing Loki/LogQL, Prometheus/PromQL or Tempo/Jaeger. Connect logs, metrics and traces through OpenTelemetry concepts and .NET diagnostics. Deliver a reproducible timeline with one explicitly unanswered question.
3. **Build interaction fundamentals alongside each exercise.** HTTP, curl, PowerShell, JSON, jq, XML, XPath, YAML, SQL, regex, ripgrep, standard streams and exit codes. Practice pagination, filtering, sorting, time zones and structured errors.
4. **Inspect data.** PostgreSQL, MongoDB, OpenSearch, Kafka and Databricks. Compare one synthetic record across a query, search result, event and job history. Record freshness and limits on access.
5. **Follow a contract.** Practice [spec-first OpenAPI governance](APIs/OpenAPI/README.md), then use the [parallel Data API/BFF recipe](RECIPES/spec-first-parallel-delivery.md) and [field recipe](RECIPES/add-response-field.md). Trace a field from a handler to a serialized response across REST, Postman, gateways, C#, .NET and CQRS.
6. **Connect delivery to behavior.** Git, Azure DevOps, single-trunk development, feature flags and Playwright. Distinguish merged, deployed, enabled and rendered.
7. **Make healthy code a first-class citizen.** Measure hotspots (`complexity × Git churn`) and structural biomarkers offline, refactor active hotspots first, and enforce code-health gates via the [healthy code refactoring plan](PLANS/healthy-code-plan.md).
