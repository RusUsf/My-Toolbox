# Hospital API · Postman and .NET

Run the lab's [six controllers](Controllers/) against a disposable relational database. Their entity types and EF model mapping live in [Models](Models/) and compile directly with this self-contained host.

This host uses .NET 10, an in-memory SQLite database and a synthetic API key exercise. A passing run covers the controllers, serialization, HTTP routing and SQLite persistence. It cannot establish SQL Server or deployment parity.

## Step 0 — Recon

Run from the repo root in `pwsh -NoProfile`. Expect SDK 10, both 10.0 runtimes and a free port for a new instance.

```powershell
./FUNDAMENTALS/Get-Preflight.ps1 -Path ./APIs/Postman/HospitalLab -Port 5187
git grep -n -E 'CreateBuilder|UseUrls|AddDbContext|MapControllers|UseSwagger' -- ./APIs/Postman/HospitalLab/Program.cs
```

## .NET CLI loop

**1. Discover** the active SDK, shared frameworks and package graph. Inspect dotnet info locally. Paths and configuration can identify your machine.

```powershell
dotnet --info
dotnet --list-sdks
dotnet --list-runtimes
$api = './APIs/Postman/HospitalLab/HospitalLab.csproj'
$tests = './APIs/Postman/HospitalLab.Tests/HospitalLab.Tests.csproj'
```

**2. Understand** [Program.cs](Program.cs) and the [project links](HospitalLab.csproj). Each app creates a unique shared-memory database held open by a single connection. Each [xUnit case](../HospitalLab.Tests/DoctorTests.cs) creates its own WebApplicationFactory and HttpClient. The in-process tests do not bind port 5187.

**3. Interact** with restored metadata. On a fresh checkout, explicitly restore approved dependencies once with `dotnet restore $tests`. The offline runner never installs tools or restores packages.

```powershell
$graph = dotnet list $api package --include-transitive --format json --no-restore | ConvertFrom-Json
$graph.projects[0].frameworks[0] | Select-Object framework, topLevelPackages, transitivePackages
dotnet build $tests -c Release --no-restore -warnaserror
```

**4. Practice** standalone HTTP in a separate terminal when 5187 is free.

```powershell
dotnet run --project ./APIs/Postman/HospitalLab --no-launch-profile --no-restore
```

Keep the process running. Stop it with Ctrl+C to discard all rows. If the port is in use, check the identity endpoint before starting another copy. [Swagger UI](http://127.0.0.1:5187/swagger/index.html) shows the contract. Controller calls require the X-Lab-Key header, including requests from other HTTP clients. The public value fixture-only is a teaching aid. Never substitute a Postman account key.

**5. Verify** from the first terminal. The TRX records CRUD, missing key (401), missing ID (404) and invalid input (400). The last three commands test the live server.

```powershell
dotnet test $tests --no-restore -c Release --logger 'trx;LogFileName=hospital.trx'
Invoke-RestMethod http://127.0.0.1:5187/lab -NoProxy
./APIs/Postman/Test-Hospital.ps1 -Single
./APIs/Postman/Test-Hospital.ps1
```

**6. Automate** with `pwsh -NoProfile -File ./tests/Test-Examples.ps1 -All`. Requires the restored project and the [Postman dependencies](../README.md). Reuses an identified disposable host or temporarily starts a Release host. A pre-existing instance may run older code. Restart after edits. The runner does not call workspace sync.

**7. Transfer** the standalone repository and restore explicitly on the destination. Review TRX under HospitalLab.Tests/TestResults and native Postman JSON in the ignored output directory. Keep raw artifacts local because they can include identities, paths, headers and response bodies.

| Observation | Next check |
| --- | --- |
| Unreachable | Check process, listener and URL before auth |
| 401 or 403 | Missing or rejected fixture key versus forbidden access |
| 200 with [] | Check fixture lifetime and filters |
| Failed assertion | Inspect expected versus actual in TRX or run.executions |
| Missing report | Check process exit code, build and reporter configuration |

The single run needs only the collection. The default run adds the environment and [two synthetic rows](../doctors.json). Both regenerate local artifacts from live Swagger, then run the pinned Postman CLI. The lab touches only new synthetic doctors. A failed run can leave rows until restart.

## Run in Postman desktop

1. In the synced workspace, open **Collections** and search for **Hospital | Local regression**. If already published, skip import. For a separate local setup, click **Import** and select `APIs/Postman/output/hospital.postman_collection.json`. Imports into a shared workspace may sync with teammates.
2. Select **No environment**. Open **Hospital | Local regression** and choose **Run**. Include all three folders in order. Start a manual run with one iteration. The host and fixture key have collection defaults.
3. Check for **14 requests and 26 passing assertions**. Expand the create response to inspect its generated ID. Check the update and the final 404. That 404 and the missing-key 401 are successful negative tests. Run the entire collection because the ID lives only for one run.
4. Select **Hospital | Loopback** in the synced workspace, or import `output/hospital.postman_environment.json` for a local setup. Select `doctors.json` as the Runner data file if supported. Expect **28 requests and 52 assertions**. [Postman data-file documentation](https://learning.postman.com/docs/tests-and-scripts/running-collections/test-data/working-with-data-files) describes plan availability. The CLI run uses the two rows locally.

CLI results are saved locally. Run in the desktop Runner to see its results there. If all requests skip, remove a conflicting baseUrl override. If the connection fails, check the server. If an authorized request returns 401, check inherited API Key authorization and the selected environment.

## Inspect each step

| Folder | Requests | What to inspect |
| --- | --- | --- |
| 01 | GET /lab, GET /api/Doctor without auth | Host identity, auth override, expected 401 |
| 02 | One GET per controller | Swagger paths, inherited header, 200 and JSON arrays |
| 03 | POST, GET, PUT, GET, DELETE, GET | 201, 200, 204, 200, 204, 404. Check response shape, ID propagation, persisted designation and deletion |

Read [hospital.mjs](../hospital.mjs) for the pre-request script, collection auth, request construction and post-response tests. It checks the live routes and selected Doctor schema types before generation. The checks cover a subset of the full OpenAPI document. The raw contract is saved as output/hospital.openapi.json.

### Native commands and agent replay

Use [Test-Hospital.ps1](../Test-Hospital.ps1) for recorded runs. It checks exact totals to catch silent skips and writes native *.run.json and compact JSON summaries in output/history/single or output/history/data. Compare results within a mode:

```powershell
Get-ChildItem ./APIs/Postman/output/history/data/*.json -Exclude '*.run.json' | Sort-Object Name | ForEach-Object {
    Get-Content $_.FullName -Raw | ConvertFrom-Json
} | Select-Object utc, requests, assertions, assertionsFailed, contractChanged, assertionDelta
```

The hash comparison flags any serialized specification change. Review the actual diff before calling it a breaking change. The wrapper reads run.summary in the native CLI JSON report. Generated files are ignored by Git. Edit the generator for lasting changes. Regeneration does not update desktop or cloud copies.

## Sync the lab and verify the cloud copies

From the repo root with the disposable server running, use a Postman account key file for these management calls only. The public fixture-only value belongs to the local API. Keep the account key out of Postman variables and Git.

```powershell
$keyFile = './Secrets/Postman_API_KEY.txt'
./APIs/Postman/Get-LabWorkspace.ps1 -KeyFile $keyFile -ShowDetails
$id = [guid](Read-Host 'Target lab workspace ID')
./APIs/Postman/Sync-Hospital.ps1 -WorkspaceId $id -KeyFile $keyFile
```

Review the plan. The next command publishes the synthetic collection and environment to the specified workspace. It regenerates both from the live local API. The raw Swagger document, data file and run reports stay on disk.

```powershell
./APIs/Postman/Sync-Hospital.ps1 -WorkspaceId $id -KeyFile $keyFile -Apply
./APIs/Postman/Test-Hospital.ps1 -CloudExport $id -Single
./APIs/Postman/Test-Hospital.ps1 -CloudExport $id
```

| Plan | Management API operation |
| --- | --- |
| Create | POST to the workspace-scoped [collections](https://learning.postman.com/api-docs/api-reference/collections/create-collection) or environments endpoint |
| Update | PUT the regenerated document to the recorded UID after checking its workspace membership and revision |
| Unchanged | Skip the write. With -Apply, refresh the local download |

The two operations are separate. If one fails, inspect the workspace before retrying. Preserve output/cloud/&lt;workspace-id&gt; and its state files. A same-name resource with no matching saved identity stops the sync. A changed server revision also stops the sync. Review desktop edits and reconcile with hospital.mjs before any replacement. Do not delete the state files to force an update.

Test-Hospital uses the last downloaded copies when passed -CloudExport. It executes them locally against loopback. Single mode uses collection defaults. Data mode uses the downloaded environment and local doctors.json. CLI runs have separate history folders and do not populate the desktop Runner results.

## Scope

Tested on SDK 10.0.204 and ASP.NET Core 10.0.8. SQL Server parity requires a separate disposable provider fixture.

Verified workspace creation of both resources, collection update in place, unchanged sync and CLI replay of downloaded copies. Desktop clicks, environment replacement and SQL Server deployment parity remain unverified. For standalone specification upload see the [Postman guide](../README.md).
