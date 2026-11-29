[CmdletBinding()]
param(
    [Parameter(Mandatory)][string] $PackedDirectory,
    [Parameter(Mandatory)][string] $AppId,
    [Parameter(Mandatory)][string] $EnvironmentId,
    [Parameter(Mandatory)][string] $SourceCommit,
    [Parameter(Mandatory)][string] $OutputDirectory
)
Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'ReleaseTools.psm1') -Force
$PackedDirectory = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($PackedDirectory)
$OutputDirectory = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDirectory)
$AppId = Assert-Identifier $AppId
$EnvironmentId = Assert-Identifier $EnvironmentId
if ($SourceCommit -notmatch '^[a-fA-F0-9]{40,64}$') { throw 'A full source Git SHA is required.' }
Assert-Envelope $PackedDirectory $AppId $EnvironmentId
$build = Get-Content -LiteralPath (Join-Path $PackedDirectory 'client\build.json') -Raw | ConvertFrom-Json
if ($build.sourceCommit -ne $SourceCommit) { throw 'Packed build provenance differs from the selected source commit.' }
if (Test-Path -LiteralPath $OutputDirectory) { throw 'Release directory must be new.' }
$null = New-Item -ItemType Directory -Path $OutputDirectory
$archive = Join-Path $OutputDirectory 'app.zip'
New-PortableZip $PackedDirectory $archive
Write-Json (Join-Path $OutputDirectory 'release.json') ([ordered]@{
    schemaVersion = 1; target = 'test'; appId = $AppId; environmentId = $EnvironmentId
    sourceCommit = $SourceCommit; cliVersion = '1.0.1'
    artifactSha256 = (Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash
    clientAssetsSha256 = Get-ContentDigest (Join-Path $PackedDirectory 'client')
    payloadSha256 = Get-ContentDigest $PackedDirectory -ExcludeConfiguration
})
