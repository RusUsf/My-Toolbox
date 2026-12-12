# Discover an unfamiliar data flow safely

**Question** Which teams and components implement one visible UI field when the browser can see only the Gateway or App API?

Keep workplace data, URLs, logs, and contracts in their approved environment. Record only sanitized routes, field names, trace IDs, owners, and schema types. Confirm the environment, role, page, time window, and read-only scope before capture. Stop on denied access; do not retry authentication or authorization failures.

## 1. Capture the visible wire

In Production, export the smallest relevant browser HAR, store it only in the authorized workspace, and inspect it offline. The reader makes zero network calls and never returns headers, query strings, cookies, or payload values.

```powershell
./OBSERVABILITY/Read-HarTrace.ps1 -Path (Read-Host 'Absolute reviewed HAR path') |
    ConvertTo-Json -Depth 20
```

In Dev/QA, use the headed read-only Playwright mode. Complete SSO/MFA in the browser; never give a script or agent a password, cookie, HAR, or `storageState` file.

```powershell
node ./UI/Playwright/discover.mjs --url (Read-Host 'Approved Dev/QA page URL') --headed --browser msedge --allow-read-only-post
```

Hold the page, role, filters, and time window constant. Record the UI path, Gateway/App API route, status, response field/type schema, UTC time, and trace ID. A missing response differs from 401, 403, an empty 200, and malformed JSON. The browser observation does **not** prove which Data API or DE source served it.

## 2. Follow the trace behind the browser boundary

Use the captured trace ID and narrow UTC window in the approved logs/tracing UI. Expect a chain such as `web-edge -> app-api -> data-api -> de-store`. Check propagation of W3C `traceparent`; if a service starts a new trace, pivot on its structured correlation/request ID and timestamp. Compare route, deployment/build, status, duration, and peer service. Do not export raw log payloads.

If there is no match, verify environment, UTC conversion, sampling/retention, gateway-generated errors, and whether the response came from a cache. Treat a same-time match without a shared ID as inference, not proof. The useful evidence is a sanitized per-hop table of service, operation, status, duration, and shared trace ID.

## 3. Find code, configuration, owners, and documentation

Search wide, then clone narrow. First search read-only across every visible organization project with `az devops project list` or organization-root ADO Code/Wiki Search. Trace the likely `BE caller -> Gateway/KrakenD/OPA config -> DE Data API` path, recording inaccessible 403 boundaries without retrying them. Then scope `az repos` and `git clone` to only the one to three candidate repositories in that path.

Run Azure DevOps commands only after `az devops --help`, `az repos --help`, and the relevant extension help confirm local syntax. Authenticate using the employer-approved interactive method; never pass or print a PAT. Set organization/project defaults only if policy permits, and prefer explicit read-only arguments.

```powershell
az devops configure --list
az devops project list --organization 'https://dev.azure.com/<organization>' --output json
az repos list --organization 'https://dev.azure.com/<organization>' --project '<project>' --output json
az repos show --repository '<candidate-repo>' --organization 'https://dev.azure.com/<organization>' --project '<project>' --output json
az devops wiki list --organization 'https://dev.azure.com/<organization>' --project '<project>' --output json
az devops wiki page show --wiki '<wiki>' --path '<known-page>' --organization 'https://dev.azure.com/<organization>' --project '<project>' --output json
```

The core ADO CLI enumerates repositories and known wiki paths but may not provide organization-wide code/wiki full-text search. Use the approved Azure DevOps web Code Search/Wiki Search when available, or clone only candidate repositories you are authorized to read. Then search locally from each repository root:

```powershell
git grep -n -i -e '/api/app/orders' -e 'x-correlation-id' -e 'displayName'
rg -n -i --glob '!bin/**' --glob '!obj/**' '/api/app/orders|x-correlation-id|displayName' .
```

Pivot from the visible route to gateway routing/config, then the BFF endpoint and mapper. Pivot from the response field to the Data API handler/DTO and finally the DE projection, table, job, or contract. Use `CODEOWNERS`, repository metadata, pipeline/service connection names, README files, and wiki pages to identify owners; do not infer ownership from the last committer alone.

## 4. Write the boundary map

For each hop record: owner, repository, inbound operation/contract, outbound dependency, trace propagation, and evidence status (`Observed`, `Inferred`, or `Not tested`). Note caches, queues, feature flags, field renames such as `display_name -> displayName`, and fields deliberately removed by a BFF or gateway. Link private evidence in its authorized system rather than copying it into this toolkit.

A complete discovery establishes the visible request and schema, a correlated hidden server-to-server chain, and likely code/docs owners. It does not establish data correctness, authorization for mutation, unsampled traffic, or every consumer.
