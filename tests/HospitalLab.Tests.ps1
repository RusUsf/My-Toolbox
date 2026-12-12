#requires -Version 7.0
$ErrorActionPreference = 'Stop'

$project = './APIs/Postman/HospitalLab.Tests/HospitalLab.Tests.csproj'
$results = './APIs/Postman/HospitalLab.Tests/TestResults'
if (!(Test-Path $project)) {
    'SKIP HospitalLab absent from checkout'
    return
}
if (!(Test-Path ./APIs/Postman/HospitalLab/Controllers)) {
    'SKIP HospitalLab controller sources absent from checkout'
    return
}
if (!(Test-Path ./APIs/Postman/node_modules/postman-cli/bin/postman.js)) {
    throw 'Missing local Postman dependency. See APIs/Postman/README.md.'
}
if (!(Test-Path ./APIs/Postman/HospitalLab.Tests/obj/project.assets.json)) {
    throw 'Missing restored dependencies. See APIs/Postman/HospitalLab/README.md. Nothing was installed.'
}
$trx = "hospital-$([guid]::NewGuid()).trx"
dotnet test $project -c Release --no-restore --logger "trx;LogFileName=$trx" --results-directory $results
$code = $LASTEXITCODE
if (!(Test-Path "$results/$trx")) { throw "Missing TRX. Build or test host failed (exit $code)." }
$counts = ([xml](Get-Content "$results/$trx" -Raw)).TestRun.ResultSummary.Counters
if ($code -or [int]$counts.passed -lt 4 -or $counts.passed -ne $counts.total) {
    throw "Review TRX $trx. Passed $($counts.passed) of $($counts.total)."
}
"PASS HospitalLab TRX $($counts.passed)/$($counts.total)"

# Reuse only the disposable host. Never stop a pre-existing listener.
$owned = $null
try {
    $busy = 5187 -in [Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners().Port
    if (!$busy) {
        $start = [Diagnostics.ProcessStartInfo]::new('dotnet')
        $start.ArgumentList.Add('./APIs/Postman/HospitalLab/bin/Release/net10.0/HospitalLab.dll')
        $start.UseShellExecute = $false
        $start.CreateNoWindow = $true
        $start.Environment['Logging__LogLevel__Default'] = 'Warning'
        $owned = [Diagnostics.Process]::Start($start)
    }
    $identity = $null
    for ($attempt = 0; $attempt -lt 40; $attempt++) {
        if ($owned -and $owned.HasExited) { throw 'HospitalLab exited during startup' }
        try {
            $identity = Invoke-RestMethod 'http://127.0.0.1:5187/lab' -NoProxy -TimeoutSec 2 -MaximumRedirection 0
            break
        } catch {
            if ($_.Exception.Response) { throw "Host check HTTP $([int]$_.Exception.Response.StatusCode)" }
            if ($busy) { break }
            Start-Sleep -Milliseconds 250
        }
    }
    if (!$identity) { throw 'HospitalLab unreachable on 5187' }
    if ($identity.lab -ne 'hospital-sqlite-v1') { throw 'Unexpected listener on 5187' }
    $run = ./APIs/Postman/Test-Hospital.ps1
    "PASS HospitalLab HTTP $($run.requests) requests, $($run.assertions) assertions"
} finally {
    if ($owned) {
        if (!$owned.HasExited) { $owned.Kill(); $owned.WaitForExit() }
        $owned.Dispose()
    }
}
