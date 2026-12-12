# Postman CLI · clone, run, adapt

Start with **npm ci** and **npm test**. The portable lab needs Node.js, npm and access to the package registry on first setup. It uses the project-local Postman CLI. PowerShell examples assume version 7. The server and tests need no account, .NET, Docker, global install or administrator access.

| Goal | Shortest path |
| --- | --- |
| Check this machine | [First run](#first-run) |
| See variables, schema and timing in action | [Two-row demo](#two-row-demo) |
| Start with one route or Swagger | [Build and review](#create-portable-collections-with-assertions) |
| Reuse a generated pair across machines | [Optional workspace sync](#optional-workspace-sync) |
| Practice API key inheritance, dynamic IDs, CRUD and history | [Hospital example](HospitalLab/README.md) with .NET 10 |

## First run

Clone the standalone repository using the [root workflow](../../README.md#take-the-playbook-to-work). Generated output, restored dependencies and personal configuration stay local.

```powershell
Set-Location ./My-Toolbox
```

Use PowerShell 7 with Node.js and npm. From the repository root:

```powershell
Set-Location APIs/Postman
npm ci
npm run postman -- -v
npm test
```

Expect eight PASS lines and exit code zero. The checks cover data rows, an expected 404, JSON POST, Swagger 2.0, OpenAPI file and URL, one GET path and a deliberate assertion failure. The temporary server stops automatically. Its generated test URLs expire with it. Treat npm test as the repeatable check for humans, agents and CI.

## Two-row demo

For interactive practice, run `npm start` in one terminal. Leave it running until Ctrl+C. Open another PowerShell terminal in this directory:

```powershell
$base = 'http://127.0.0.1:43127'
Invoke-RestMethod "$base/ping"
Invoke-RestMethod "$base/openapi.json" | Select-Object openapi, info
```

Expect ok = True and version 3.0.3. For a busy port, start with `node server.mjs 43128` and change $base to match.

With the default port, run `npm run demo` in the second terminal. It builds the two demo files in output/ and executes this equivalent native workflow:

```powershell
node build.mjs --name demo --base $base --method POST --path /echo --status 200 --request sample.json --json
if ($LASTEXITCODE) { throw 'Generation failed' }
npm run postman -- collection run output/demo.postman_collection.json -e output/demo.postman_environment.json --env-var label=default --env-var marker=from-environment -d rows.json --no-report-events
if ($LASTEXITCODE) { throw 'Collection failed' }
```

Expect two requests and eight assertions. The local server echoes the query, selected headers and JSON body. [rows.json](rows.json) overrides the environment label with alpha then beta. The marker still comes from the environment. [sample.json](sample.json) checks the resulting types, allowed values and a five-second ceiling per request. Use maxMs as a smoke check only. One slow request does not identify the cause.

**Desktop equivalent** Import the demo collection and environment files, select demo and set marker to from-environment and label to alpha. Run once without a data file for four assertions. Where available, attach rows.json to the Runner for both iterations. CLI overrides apply only to that invocation. Keep the server running.

## Native CLI first

Use the lab binary below or substitute an approved installed `postman` command. Check local help for version differences. Native generation writes a v3 directory and project metadata. Run in an empty output directory on the first pass.

```powershell
New-Item -ItemType Directory -Force output | Out-Null
Push-Location output
try {
    ../node_modules/.bin/postman spec generate collection ../openapi.json -n Fundamentals
    Get-Content ./postman/collections/Fundamentals/Ping.request.yaml
} finally { Pop-Location }
```

Inspect the GET method and {{baseUrl}}/ping. Choose a different name for another run. Generated requests alone do not prove the response is correct.

## Create portable collections with assertions

The lab uses Postman's openapi-to-postmanv2 converter for importable v2.1 JSON. Choose one input. Use the raw JSON or YAML document behind Swagger UI. Each command creates a collection and environment under ignored output/. Reusing a name replaces that pair. Generation never runs the collection. Keep your own inputs outside Git, for example in output/ after creating it. Use a distinct label per project and reserve hospital for the linked .NET example.

```powershell
node build.mjs --name file --spec ./openapi.json --base $base --status 200 --json
node build.mjs --name url --spec "$base/openapi.json" --base $base --status 200 --json
node build.mjs --name route --path /ping --method GET --base $base --status 200 --json
```

With only a route, the builder creates a minimal in-memory spec. Supply the actual method and expected status. Use a concrete path such as /ping without a query or fragment. A path cannot establish request bodies, auth, parameters or a response schema. Configure those separately before testing other APIs.

For a spec, use a trusted single-file document with a shared base URL. Include any API prefix in --base. The converter generates every operation. Inspect the methods, URL variables, example values and headers first. Split mixed-status APIs into focused tests or customize the assertions per request. Do not run an unreviewed collection against a live service.

## Configure, run and verify

```powershell
$name = 'route' # or file, url
$collection = "./output/$name.postman_collection.json"
$environment = "./output/$name.postman_environment.json"
(Get-Content $environment -Raw | ConvertFrom-Json).values
./node_modules/.bin/postman collection run $collection -e $environment --no-report-events
if ($LASTEXITCODE -ne 0) { throw 'Collection failed' }
```

Expect one request, two passing assertions and zero failures. The environment sets baseUrl. To change it for one run, append `--env-var "baseUrl=$base"`. The status test is exact. Optional --json checks parseability only. Omit it for empty or non-JSON responses. To practice failure diagnosis, regenerate with --status 201 and compare the assertion output to the server's 200.

| UI | CLI or file | Compare |
| --- | --- | --- |
| Import collection and environment JSON | build.mjs | Request count, method and URL |
| Select environment | -e | Resolved baseUrl |
| Collection → Scripts → Post-response | collection.event | Expected HTTP status and Valid JSON |
| Runner → Run | collection run | Assertion names, counts and exit status |

If the connection fails, check the server terminal and port. If a spec fails to parse, verify that the URL returns the document without a redirect or login page. For an unexpected status, inspect the resolved URL and response before changing the assertion. Use synthetic inputs. The CLI reporting flag is not an offline guarantee. Check account and workspace settings before using workplace data.

## Send headers, query parameters and a JSON body

With the local server running and $base set as above, build a single POST from [echo.json](echo.json). This practice endpoint is separate from the GET-only OpenAPI example.

```powershell
node build.mjs --name echo --path /echo --method POST --request echo.json --base $base --status 200 --json
if ($LASTEXITCODE -ne 0) { throw 'Generation failed' }
./node_modules/.bin/postman collection run ./output/echo.postman_collection.json -e ./output/echo.postman_environment.json --no-report-events
```

Expect three passing assertions. The last compares the entire returned JSON object with expectedJson. It catches a missing header or a quoted number even when the status is 200.

| Fixture field | Postman UI | What to inspect |
| --- | --- | --- |
| query | Params | label=alpha |
| headers | Headers | X-Lab-Marker and automatic JSON Content-Type |
| body | Body → raw → JSON | count is numeric and enabled is boolean |
| expectedJson | Collection → Scripts → Post-response | Exact parsed object comparison |

Use string values for headers and query parameters. The builder copies these values into the collection. Keep credentials out of the fixture. To practice debugging, copy echo.json into output/, change just the expected count to 3 and rebuild with that copy. The CLI should return a nonzero exit code.

## Discover workspaces without changing them

From APIs/Postman, supply the path to your local Postman key file. Use a single raw key with no quotes. Prefer a location outside the checkout. The root Secrets folder is also ignored by Git.

```powershell
./Get-LabWorkspace.ps1 -KeyFile ../../Secrets/Postman_API_KEY.txt
```

This calls [Postman's workspace list API](https://learning.postman.com/api-docs/api-reference/workspaces/get-workspaces) directly without signing the CLI in. It shows counts by type for the first page of up to 20 workspaces. Add -ShowDetails for names and IDs in a private terminal. Compare with the workspace picker or `postman workspace list --json` in a CLI session signed into the same account. This key is for Postman management. Keep it separate from authentication for the API under test.

## Optional workspace sync

Use the reviewed files produced by build.mjs. This example assumes the route pair above. From APIs/Postman, select the intended workspace by ID. The account key file stays on this machine. Review both JSON files before sharing because they may contain hostnames, headers and examples.

```powershell
$keyFile = Read-Host 'Path to Postman key file'
./Get-LabWorkspace.ps1 -KeyFile $keyFile -ShowDetails
$id = [guid](Read-Host 'Workspace ID')
./Sync-Postman.ps1 -Name route -WorkspaceId $id -KeyFile $keyFile
```

The default command previews actions. Add `-Apply` to create missing resources or update those tracked in this checkout. An unchanged pair skips writes. An unexpected identity, revision or same-name conflict stops sync. The two writes are independent. Review the workspace after any partial failure.

**New clone with existing cloud resources** Generate a pair with the same titles, then use `-Download` to export both by unique title without changing the workspace. Inspect downloaded scripts and URLs before execution. Downloads do not grant overwrite tracking. Use the original publishing checkout for updates. Keep its ignored output/cloud directory, which stores resource IDs, revisions and downloads. For the linked lab use `./Sync-Hospital.ps1 -WorkspaceId $id -KeyFile $keyFile -Download` and the [replay instructions](HospitalLab/README.md).

## Optional standalone spec upload · untested

Only for an approved sandbox. This creates cloud resources and replaces the content of the **new** specification's root file. Use the native CLI with an authorized session. Review the workspace ID before creating anything. Keep keys out of command history.

```powershell
$pm = './node_modules/.bin/postman'
& $pm workspace list
$workspace = Read-Host 'Sandbox workspace ID'
& $pm spec create -n 'CLI fundamentals' -w $workspace -f json --spec-version 3.0
if ($LASTEXITCODE -ne 0) { throw 'Spec creation failed' }
$id = Read-Host 'New cloud spec ID'
& $pm spec get $id
```

Confirm this is the fresh empty spec and its root is index.json. Adjust the filename if needed. Run once, then inspect the generated collection in the workspace.

```powershell
Get-Content ./openapi.json -Raw | & $pm spec file update $id index.json
if ($LASTEXITCODE -ne 0) { throw 'Upload failed' }
& $pm spec generate collection $id -w $workspace -n 'CLI fundamentals'
```

Cloud generation uses the uploaded contract. The local builder's environment and tests are separate artifacts. Import the reviewed pair instead if you want those exact assertions in the UI.

## Verification and references

Windows, PowerShell 7.6.10, Node 25.2.1, npm 11.6.2, Postman CLI 1.97.2. The local suite covers eight cases. See the Hospital guide for the verified cloud lifecycle. Desktop clicks and standalone spec publishing remain unverified.

Clean sparse checkout verified with npm ci, npm test and the two-row demo. npm reported six dependency findings (two moderate and four high) with the pinned lockfile. No newer direct dependencies were listed by npm outdated. Review dependency approval before workplace use. Keep the converter limited to trusted input.

[Installation](https://learning.postman.com/docs/postman-cli/postman-cli-installation) · [CLI command index](https://learning.postman.com/docs/postman-cli/postman-cli-options/) · [Collection runner](https://learning.postman.com/docs/postman-cli/postman-cli-collections/postman-collection-run)
