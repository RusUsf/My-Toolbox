# Docker and Compose — trace a hidden multi-tier request

**Question** Can the CLI prove what the browser cannot see: `web-edge -> app-api -> data-api -> de-store`, with one trace ID and no direct host route to the Data API?

This disposable lab uses synthetic data and one shared Docker Official Image. Only `web-edge` publishes a port, and only on `127.0.0.1:43181`. All four services communicate by Compose DNS on an isolated internal `application` network; `web-edge` also attaches to an edge-only bridge so Docker Desktop can publish its loopback port. A passing fixture establishes this local topology only; it does not prove a workplace deployment, security policy, production routing, or data correctness.

## Step 0 — read-only recon

From the repository root in PowerShell 7:

```powershell
pwsh -NoProfile -File ./FUNDAMENTALS/Get-Preflight.ps1 -Path ./CONTAINERS/Docker -Port 43181 -Require docker
docker version --format '{{json .}}'
docker info --format '{{json .ServerVersion}}'
docker compose version
docker compose up --help
docker compose ps --help
docker compose logs --help
```

`docker` on PATH does not prove the daemon is ready; `docker info` must succeed. Inspect local help because Compose features vary. This lab requires `up --wait`, `ps --format json`, `logs --since`, and `config --format json`. It does not install Docker, enable virtualization, change Docker Desktop settings, or require administrator privileges.

The services share `node:22.24.0-alpine3.24`, so the layer is downloaded once and containers start without builds. The full version/Alpine tag limits drift, but registry tags are mutable. The automated report records the resolved repository digest; for a controlled environment, review and pin an approved multi-platform digest through its normal dependency-update process.

## Resource model

| Team boundary | Compose service | Address seen by its caller | Host published? | Contract behavior |
| --- | --- | --- | --- | --- |
| Front end / gateway | `web-edge` | `http://web-edge:43184` | `127.0.0.1:43181` only | UI plus `/api/app/*` proxy |
| Application API / BFF | `app-api` | `http://app-api:43183` | No | maps `display_name` to `displayName`, removes `raw_cost` |
| Data API | `data-api` | `http://data-api:43182` | No | domain record and structured trace log |
| Data engineering store | `de-store` | `http://de-store:43180` | No | synthetic source record in a named volume |

Compose service names are DNS names only inside the `application` network. `expose` documents an internal port; it does not publish it. The named `de-data` volume is seeded from `seed/orders.json` and removed by `down -v`.

## Docker Desktop UI ↔ CLI Rosetta table

| Docker Desktop observation/action | Native CLI | Structured evidence and interpretation |
| --- | --- | --- |
| Engine status and versions | `docker info`; `docker version --format '{{json .}}'` | A server response distinguishes ready from client-only installation |
| Review resolved Compose app | `docker compose -f ./CONTAINERS/Docker/compose.yaml config --format json` | Check ports, environment, mounts, networks, healthchecks before creation |
| Start and wait for readiness | `docker compose -f ./CONTAINERS/Docker/compose.yaml up -d --wait --wait-timeout 90` | Nonzero means startup/readiness failed; inspect before retrying |
| Containers list | `docker compose -f ./CONTAINERS/Docker/compose.yaml ps --format json` | Parse state, health, exit code, and publishers; do not scrape the table |
| Logs view with time filter | `docker compose -f ./CONTAINERS/Docker/compose.yaml logs --since 5m --no-color` | Bounded logs; JSON application lines carry service, status, duration, trace ID |
| Container details | `docker inspect <container-id>` | Effective ports, mounts, health history, network/IP, and command |
| Open published app | `Invoke-RestMethod http://127.0.0.1:43181/api/app/orders/order-7 -NoProxy` | Browser-visible BFF contract only; it cannot expose hidden calls by itself |
| Delete app and volumes | `docker compose -f ./CONTAINERS/Docker/compose.yaml down -v --remove-orphans` | Removes this project’s containers, network, and named volume |

## Seven-step loop

### 1. Discover

Run Step 0 and record Docker Engine, Compose, image tag, resolved digest, free port, and daemon/context. A denied daemon is an access problem; a missing socket/pipe is unavailable; neither is an empty result. Do not switch contexts or Docker Desktop settings without confirming the intended environment.

### 2. Understand

Inspect the resolved model before startup:

```powershell
docker compose -f ./CONTAINERS/Docker/compose.yaml config --format json |
    ConvertFrom-Json -Depth 100
```

Expect exactly one published service, `web-edge`, bound to loopback. `depends_on` with `service_healthy` orders readiness, while healthchecks answer only a shallow local `/health` request. They do not prove the end-to-end contract.

### 3. Interact

```powershell
docker compose -f ./CONTAINERS/Docker/compose.yaml up -d --wait --wait-timeout 90
docker compose -f ./CONTAINERS/Docker/compose.yaml ps --format json
Invoke-RestMethod http://127.0.0.1:43181/api/app/orders/order-7 -NoProxy
```

Expect `{ id, status, displayName }`; `raw_cost` must not cross the BFF boundary. A request to `http://127.0.0.1:43182/health` must be unreachable because the Data API port is not published. Confirm independently with `docker inspect` and verify `NetworkSettings.Ports['43182/tcp']` has no host binding.

### 4. Practice container DNS and traces

The application calls `app-api`, `data-api`, and `de-store` by Compose service name. Follow one browser request by its W3C trace ID:

```powershell
$since = [datetimeoffset]::UtcNow.AddMinutes(-5).ToString('o')
docker compose -f ./CONTAINERS/Docker/compose.yaml logs --since $since --no-color --no-log-prefix
```

Save only the synthetic JSON lines to a temporary file and pass the visible trace ID to `./OBSERVABILITY/Request-Logs/Find-Request.ps1`. Expect four events with the same trace ID. DNS reachability alone does not establish a healthy HTTP dependency.

### 5. Verify positive, negative, and regression cases

The automated flow checks resolved configuration, four healthy containers, the unpublished Data API, the visible schema, four-hop correlation, and a deliberate missing-record 404 at every hop:

```powershell
pwsh -NoProfile -File ./CONTAINERS/Docker/Test-DockerFlow.ps1
```

Its `finally` block runs `down -v --remove-orphans`, including after assertion failure. The sanitized report is written under ignored `CONTAINERS/Docker/output/`.

### 6. Diagnose

Use bounded structured observations:

```powershell
docker compose -f ./CONTAINERS/Docker/compose.yaml ps --format json
docker compose -f ./CONTAINERS/Docker/compose.yaml logs --since 10m --no-color --tail 100
$id = docker compose -f ./CONTAINERS/Docker/compose.yaml ps -q data-api
docker inspect $id | ConvertFrom-Json -Depth 100
```

- `unhealthy`: inspect `.State.Health.Log`; distinguish a failed health command from a failed downstream contract.
- `exited`: inspect `.State.ExitCode`, `.State.Error`, command, and recent logs. A crash loop differs from a healthy process returning HTTP 500.
- Port error: identify the exact loopback listener before changing the lab port. Do not stop an unrelated process.
- Environment error: compare `docker compose config --format json` with documented variable names. Never print real secrets; this lab has none.
- DNS error: verify both services share the same network and use the service name plus **container** port, not `localhost` or the host port.
- HTTP 401/403/404/500: preserve the status. Do not label an HTTP response “unreachable.”

After diagnosis, clean only this Compose project:

```powershell
docker compose -f ./CONTAINERS/Docker/compose.yaml down -v --remove-orphans
```

### 7. Automate and transfer

From a clean repository clone:

```powershell
pwsh -NoProfile -File ./tests/Test-Examples.ps1 -All
```

The combined runner executes the lab when the Docker daemon responds; a stopped daemon is an explicit `SKIP`. Transfer the boundary pattern and evidence checks to an approved sandbox; do not copy workplace endpoints, payloads, logs, credentials, or Docker contexts into this fixture.
