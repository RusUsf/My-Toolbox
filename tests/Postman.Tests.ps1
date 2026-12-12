#requires -Version 7.0
$ErrorActionPreference = 'Stop'

if (!(Test-Path ./APIs/Postman/test.mjs)) {
    'SKIP APIs/Postman absent from checkout'
    return
}
if (!(Test-Path ./APIs/Postman/node_modules/postman-cli/bin/postman.js)) {
    throw 'Missing local Postman dependency. See APIs/Postman/README.md.'
}
node ./APIs/Postman/test.mjs
if ($LASTEXITCODE) { throw 'Local Postman fixtures failed' }
