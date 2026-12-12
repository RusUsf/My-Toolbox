#requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Mandatory, ValueFromPipeline)]
    [ValidateNotNullOrEmpty()]
    [string]$Token,

    [datetimeoffset]$Now = [datetimeoffset]::UtcNow,

    [switch]$IncludeSubject
)

begin {
    function ConvertFrom-Base64UrlJson {
        param([Parameter(Mandatory)][string]$Segment, [Parameter(Mandatory)][string]$Name)

        if ($Segment -notmatch '^[A-Za-z0-9_-]+$') {
            throw "Malformed JWT: $Name is not Base64URL."
        }
        $base64 = $Segment.Replace('-', '+').Replace('_', '/')
        switch ($base64.Length % 4) {
            0 { }
            2 { $base64 += '==' }
            3 { $base64 += '=' }
            default { throw "Malformed JWT: $Name has invalid Base64URL length." }
        }
        try {
            $bytes = [Convert]::FromBase64String($base64)
            $json = [Text.UTF8Encoding]::new($false, $true).GetString($bytes)
            return $json | ConvertFrom-Json -Depth 100 -ErrorAction Stop
        } catch {
            throw "Malformed JWT: $Name is not valid UTF-8 JSON."
        }
    }

    function ConvertFrom-NumericDate {
        param($Value, [string]$Name)
        if ($null -eq $Value) { return $null }
        try {
            $seconds = [long]$Value
            if ([decimal]$Value -ne [decimal]$seconds) { throw 'fractional value' }
            return [datetimeoffset]::FromUnixTimeSeconds($seconds).UtcDateTime.ToString('o')
        } catch {
            throw "Malformed JWT: $Name must be an integer NumericDate."
        }
    }
}

process {
    $segments = $Token.Split('.')
    if ($segments.Count -ne 3 -or $segments | Where-Object { $_.Length -eq 0 }) {
        throw 'Malformed JWT: expected exactly three non-empty dot-separated segments.'
    }

    $header = ConvertFrom-Base64UrlJson -Segment $segments[0] -Name 'header'
    $payload = ConvertFrom-Base64UrlJson -Segment $segments[1] -Name 'payload'
    if ($header -isnot [pscustomobject] -or $payload -isnot [pscustomobject]) {
        throw 'Malformed JWT: header and payload must be JSON objects.'
    }

    $iatUtc = ConvertFrom-NumericDate $payload.iat 'iat'
    $nbfUtc = ConvertFrom-NumericDate $payload.nbf 'nbf'
    $expUtc = ConvertFrom-NumericDate $payload.exp 'exp'
    $isExpired = if ($null -eq $payload.exp) { $null } else {
        [datetimeoffset]::FromUnixTimeSeconds([long]$payload.exp) -le $Now.ToUniversalTime()
    }

    [pscustomobject][ordered]@{
        Alg        = $header.alg
        Kid        = $header.kid
        Typ        = $header.typ
        Iss        = $payload.iss
        Aud        = $payload.aud
        Sub        = if ($null -eq $payload.sub) { $null } elseif ($IncludeSubject) { $payload.sub } else { '[REDACTED]' }
        Scp        = $payload.scp
        Roles      = $payload.roles
        IatUtc     = $iatUtc
        NbfUtc     = $nbfUtc
        ExpUtc     = $expUtc
        IsExpired  = $isExpired
        EvaluatedAtUtc = $Now.ToUniversalTime().UtcDateTime.ToString('o')
    }
}
