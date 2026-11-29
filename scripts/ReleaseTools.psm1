Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

function Assert-Identifier {
    param([string] $Value)
    $id = [guid]::Empty
    if (-not [guid]::TryParse($Value, [ref] $id) -or $id -eq [guid]::Empty) {
        throw 'A configured, nonempty app/environment GUID is required.'
    }
    return $id.ToString()
}

function Write-Json {
    param([string] $Path, $Value)
    $Path = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    [IO.File]::WriteAllText($Path, ($Value | ConvertTo-Json -Depth 50), [Text.UTF8Encoding]::new($false))
}

function Get-ContentDigest {
    param([string] $Directory, [switch] $ExcludeConfiguration)
    $Directory = (Get-Item -LiteralPath $Directory).FullName.TrimEnd('\', '/')
    [string[]] $lines = @(
        foreach ($file in Get-ChildItem -LiteralPath $Directory -File -Recurse -Force) {
            if ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Symlink payloads are not supported.' }
            $relative = $file.FullName.Substring($Directory.Length + 1).Replace('\', '/')
            if ($ExcludeConfiguration -and $relative -match '^(?:ms\.config(?:\.[^/]+)?|ms\.[^/]+\.config)\.json$') { continue }
            $relative + ' ' + (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
        }
    )
    [Array]::Sort($lines, [StringComparer]::Ordinal)
    $hash = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($hash.ComputeHash([Text.Encoding]::UTF8.GetBytes(($lines -join "`n"))))).Replace('-', '') }
    finally { $hash.Dispose() }
}

function Get-ConfigurationFiles {
    param([string] $Directory)
    return @(Get-ChildItem -LiteralPath $Directory -File | Where-Object {
        $_.Name -match '^(?:ms\.config(?:\.[^.]+)?|ms\.[^.]+\.config)\.json$'
    })
}

function Assert-Envelope {
    param([string] $Directory, [string] $AppId, [string] $EnvironmentId)
    foreach ($relative in @('ms.config.json', 'manifest.json', 'client\index.html', 'client\build.json')) {
        if (-not (Test-Path -LiteralPath (Join-Path $Directory $relative) -PathType Leaf)) {
            throw "Demo envelope is missing $relative."
        }
    }
    foreach ($file in Get-ConfigurationFiles $Directory) {
        $config = Get-Content -LiteralPath $file.FullName -Raw | ConvertFrom-Json
        if ($config.appId -ne $AppId -or $config.environmentId -ne $EnvironmentId -or
            $config.repoType -ne 'none' -or $config.cloud -ne 'public') {
            throw "Wrong target identity in $($file.Name)."
        }
        foreach ($unsupported in @('connectionReferences', 'projectId', 'repositoryId', 'externalRepoUrl')) {
            if ($null -ne $config.PSObject.Properties[$unsupported] -and $config.$unsupported) {
                throw 'This public demo supports standalone, connector-free artifacts only.'
            }
        }
    }
}

function New-PortableZip {
    param([string] $Directory, [string] $Path)
    $Directory = (Get-Item -LiteralPath $Directory).FullName.TrimEnd('\', '/')
    $Path = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    $stream = [IO.File]::Open($Path, [IO.FileMode]::CreateNew)
    try {
        $zip = [IO.Compression.ZipArchive]::new($stream, [IO.Compression.ZipArchiveMode]::Create, $true)
        try {
            foreach ($file in Get-ChildItem -LiteralPath $Directory -File -Recurse -Force) {
                $entry = $zip.CreateEntry($file.FullName.Substring($Directory.Length + 1).Replace('\', '/'))
                $inputStream = [IO.File]::OpenRead($file.FullName)
                $outputStream = $entry.Open()
                try { $inputStream.CopyTo($outputStream) }
                finally { $inputStream.Dispose(); $outputStream.Dispose() }
            }
        }
        finally { $zip.Dispose() }
    }
    finally { $stream.Dispose() }
}

function Expand-VerifiedZip {
    param([string] $Path, [string] $ExpectedDigest, [string] $Directory)
    $Path = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path)
    $Directory = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Directory)
    if (Test-Path -LiteralPath $Directory) { throw 'Extraction requires a new directory.' }
    $stream = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read)
    try {
        if ($ExpectedDigest -notmatch '^[A-Fa-f0-9]{64}$' -or
            (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash -ne $ExpectedDigest) {
            throw 'Release artifact checksum mismatch.'
        }
        $zip = [IO.Compression.ZipArchive]::new($stream, [IO.Compression.ZipArchiveMode]::Read, $true)
        try {
            $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
            foreach ($entry in $zip.Entries) {
                $name = $entry.FullName
                if ($name.StartsWith('/') -or $name.Contains('\') -or $name.Contains(':') -or
                    @($name.Split('/') | Where-Object { $_ -in @('.', '..') }).Count -gt 0 -or
                    -not $seen.Add($name) -or (($entry.ExternalAttributes -shr 16) -band 61440) -eq 40960) {
                    throw "Unsafe or duplicate archive entry: $name"
                }
            }
        }
        finally { $zip.Dispose() }
        [IO.Compression.ZipFile]::ExtractToDirectory($Path, $Directory)
    }
    finally { $stream.Dispose() }
}

function Assert-TestEvidence {
    param($Release, $Evidence)
    if ($Release.schemaVersion -ne 1 -or $Release.target -ne 'test' -or
        $Evidence.verified -isnot [bool] -or -not $Evidence.verified -or
        $Evidence.appId -ne $Release.appId -or $Evidence.environmentId -ne $Release.environmentId -or
        $Evidence.artifactSha256 -ne $Release.artifactSha256 -or
        $Evidence.sourceCommit -ne $Release.sourceCommit -or
        $Evidence.platformCommit -notmatch '^[a-fA-F0-9]{40,64}$') {
        throw 'Production requires matching verified test-release evidence.'
    }
}

Export-ModuleMember -Function Assert-Identifier, Write-Json, Get-ContentDigest, Get-ConfigurationFiles, Assert-Envelope, New-PortableZip, Expand-VerifiedZip, Assert-TestEvidence
