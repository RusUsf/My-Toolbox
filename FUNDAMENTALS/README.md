# PowerShell, JSON and HTTP

## Inspect a JWT offline

`Read-Jwt.ps1` decodes a JWT locally without making network calls or validating its signature. By default it emits only selected diagnostic claims, redacts `sub`, and never emits the raw token or signature. Use an approved local token source; command-line arguments may be visible to other processes or shell history.

```powershell
$jwt = Read-Host 'Paste JWT'
./FUNDAMENTALS/Read-Jwt.ps1 -Token $jwt -Now ([datetimeoffset]'2026-01-01T00:00:00Z') | Format-List
```

Inspect `alg`, `kid`, `iss`, `aud`, UTC timestamps, and `IsExpired`, then independently obtain the issuer metadata and JWKS from the authorized environment to establish trust. Decoding alone never proves issuer identity, signature validity, authorization, or revocation. `-IncludeSubject` explicitly reveals `sub`; omit it for safer evidence.

## Step 0 — read-only preflight

From the repository root in `pwsh -NoProfile`:

~~~powershell
./FUNDAMENTALS/Get-Preflight.ps1 -Path ./APIs/Postman/HospitalLab -Strict | ConvertTo-Json
$LASTEXITCODE
./FUNDAMENTALS/Get-Preflight.ps1 -Path ./APIs/Postman -Port 43127,5187 -Require git,node,npm
~~~

By default even BLOCKED findings are informational. Strict fails on any BLOCKED row. Require takes exact Item names and fails only for selected blockers, including unknown names. It promotes selected warnings. Use comma-separated names with `pwsh -NoProfile -File` or arrays inside PowerShell. Ports check availability to start another listener. A running lab should appear busy.

Scan the smallest relevant directory. The scanner walks literal project targets and nearby SDK pins, skips generated directories and links, and assumes normal framework-dependent execution. Conditions, inherited targets, custom roll-forward, alternative runtime installations, workspaces and complex Node ranges may need manual review. SDK presence does not prove a restore or build will work. Source checks inspect configuration only, mask custom feeds and do not contact them. Browser checks indicate installation or cache presence only.

## Compare JSON

Practice on a saved response before connecting to a service. From the repository root in PowerShell 7, run each block in the same session.

```powershell
$before = '{"id":"order-7","status":"ready"}' | ConvertFrom-Json
$after = '{"id":"order-7","status":"ready","displayName":"Sample order"}' | ConvertFrom-Json
Compare-Object $before.PSObject.Properties.Name $after.PSObject.Properties.Name
```

Expect displayName with the marker `=>`, meaning only the second object has this property. A key comparison misses value changes. Check the original values separately.

```powershell
$before.id -ceq $after.id
$before.status -ceq $after.status
$after.PSObject.Properties.Name -ccontains 'displayName'
$after.displayName -ceq 'Sample order'
```

All four expressions should return True. Checking presence separately distinguishes an absent key from a key holding null. This flat example does not validate nested schemas or JSON types.

## From a UI to HTTP

For an authorized read, match the browser Network panel's method, path, query parameters, negotiated content type and environment. Use the approved authentication method for that environment. Keep credentials out of examples. Compare status and headers before parsing the body.

Draft live example for a configured sandbox with a non-sensitive JSON endpoint. Supply the URI in the current session.

```powershell
$response = Invoke-WebRequest -Uri $env:DEMO_ORDER_URI -Method Get -Headers @{Accept='application/json'} -TimeoutSec 15 -ErrorAction Stop
$response.StatusCode
$response.Headers['Content-Type']
$order = $response.Content | ConvertFrom-Json -ErrorAction Stop
$order.PSObject.Properties.Name
```

A transport error, HTTP failure, unexpected content type and empty result require different investigations. For collections check pagination before comparing counts. Keep objects until the final display step. See the [log exercise](../OBSERVABILITY/Request-Logs/README.md) for structured output.
