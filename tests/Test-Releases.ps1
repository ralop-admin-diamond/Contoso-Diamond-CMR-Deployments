$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$scripts = Join-Path (Split-Path -Parent $PSScriptRoot) 'scripts'
Import-Module (Join-Path $scripts 'ReleaseTools.psm1') -Force
$fixture = Join-Path ([IO.Path]::GetTempPath()) ('cmr-release-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $fixture
$script:passed = 0
function Assert-Rejected {
    param([scriptblock] $Action, [string] $Message)
    try { & $Action; throw 'Expected failure did not occur.' }
    catch {
        if ($_.Exception.Message -notlike "*$Message*") { throw }
        $script:passed++
    }
}
try {
    $testApp = [guid]::NewGuid().ToString()
    $testEnvironment = [guid]::NewGuid().ToString()
    $prodApp = [guid]::NewGuid().ToString()
    $prodEnvironment = [guid]::NewGuid().ToString()
    $sha = 'a' * 40
    $envelope = Join-Path $fixture 'packed'
    & (Join-Path $scripts 'Configure-Context.ps1') -AppId $testApp -EnvironmentId $testEnvironment -Directory $envelope
    $null = New-Item -ItemType Directory -Path (Join-Path $envelope 'client')
    [IO.File]::WriteAllText((Join-Path $envelope 'client\index.html'), '<html>Demo</html>')
    Write-Json (Join-Path $envelope 'client\build.json') @{ sourceCommit = $sha }
    Write-Json (Join-Path $envelope 'manifest.json') @{ cliVersion = '1.0.1'; clientDirectory = 'client' }
    Copy-Item -LiteralPath (Join-Path $envelope 'ms.config.json') -Destination (Join-Path $envelope 'ms.prod.config.json')
    $testDirectory = Join-Path $fixture 'test'
    & (Join-Path $scripts 'New-TestRelease.ps1') -PackedDirectory $envelope -AppId $testApp `
        -EnvironmentId $testEnvironment -SourceCommit $sha -OutputDirectory $testDirectory
    $parent = Get-Content -LiteralPath (Join-Path $testDirectory 'release.json') -Raw | ConvertFrom-Json
    $evidence = [ordered]@{
        verified = $true; appId = $testApp; environmentId = $testEnvironment
        artifactSha256 = $parent.artifactSha256; sourceCommit = $sha; platformCommit = 'b' * 40
    }
    Write-Json (Join-Path $testDirectory 'test-verification.json') $evidence
    $script:passed++
    Push-Location -LiteralPath $fixture
    try {
        & (Join-Path $scripts 'Configure-Context.ps1') -AppId $testApp -EnvironmentId $testEnvironment -Directory .\relative-context
        if (-not (Test-Path -LiteralPath (Join-Path $fixture 'relative-context\ms.config.json'))) {
            throw 'Relative paths must follow PowerShell location, not process working directory.'
        }
        $script:passed++
    }
    finally { Pop-Location }
    Assert-Rejected { & (Join-Path $scripts 'New-TestRelease.ps1') -PackedDirectory $envelope -AppId $testApp `
        -EnvironmentId $testEnvironment -SourceCommit ('c' * 40) -OutputDirectory (Join-Path $fixture 'drift') } 'provenance differs'
    Assert-Rejected { & (Join-Path $scripts 'Configure-Context.ps1') -AppId ([guid]::Empty.ToString()) `
        -EnvironmentId $testEnvironment -Directory (Join-Path $fixture 'empty') } 'nonempty'
    Assert-Rejected { & (Join-Path $scripts 'Promote-Release.ps1') -TestReleaseDirectory $testDirectory `
        -AppId $testApp -EnvironmentId $prodEnvironment -OutputDirectory (Join-Path $fixture 'same-app') } 'separate'
    Assert-Rejected { & (Join-Path $scripts 'Promote-Release.ps1') -TestReleaseDirectory $testDirectory `
        -AppId $prodApp -EnvironmentId $testEnvironment -OutputDirectory (Join-Path $fixture 'same-environment') } 'separate'
    $evidence.verified = $false
    Write-Json (Join-Path $testDirectory 'test-verification.json') $evidence
    Assert-Rejected { & (Join-Path $scripts 'Promote-Release.ps1') -TestReleaseDirectory $testDirectory `
        -AppId $prodApp -EnvironmentId $prodEnvironment -OutputDirectory (Join-Path $fixture 'unverified') } 'matching verified'
    $evidence.verified = $true
    $evidence.sourceCommit = 'd' * 40
    Write-Json (Join-Path $testDirectory 'test-verification.json') $evidence
    Assert-Rejected { & (Join-Path $scripts 'Promote-Release.ps1') -TestReleaseDirectory $testDirectory `
        -AppId $prodApp -EnvironmentId $prodEnvironment -OutputDirectory (Join-Path $fixture 'wrong-evidence') } 'matching verified'
    $evidence.sourceCommit = $sha
    Write-Json (Join-Path $testDirectory 'test-verification.json') $evidence
    $prodDirectory = Join-Path $fixture 'prod'
    & (Join-Path $scripts 'Promote-Release.ps1') -TestReleaseDirectory $testDirectory `
        -AppId $prodApp -EnvironmentId $prodEnvironment -OutputDirectory $prodDirectory
    $prod = Get-Content -LiteralPath (Join-Path $prodDirectory 'release.json') -Raw | ConvertFrom-Json
    if ($prod.sourceCommit -ne $sha -or $prod.buildPerformed -ne $false -or
        $prod.payloadSha256 -ne $parent.payloadSha256 -or $prod.clientAssetsSha256 -ne $parent.clientAssetsSha256 -or
        $prod.parentArtifactSha256 -ne $parent.artifactSha256) { throw 'Promotion rebuilt or changed the tested payload.' }
    Assert-Envelope (Join-Path $prodDirectory 'envelope') $prodApp $prodEnvironment
    $script:passed++
    $archive = Join-Path $testDirectory 'app.zip'
    $stream = [IO.File]::Open($archive, [IO.FileMode]::Append)
    try { $stream.WriteByte(1) } finally { $stream.Dispose() }
    Assert-Rejected { & (Join-Path $scripts 'Promote-Release.ps1') -TestReleaseDirectory $testDirectory `
        -AppId $prodApp -EnvironmentId $prodEnvironment -OutputDirectory (Join-Path $fixture 'corrupt') } 'checksum mismatch'
    $unsafe = Join-Path $fixture 'unsafe.zip'
    $stream = [IO.File]::Open($unsafe, [IO.FileMode]::CreateNew)
    $zip = [IO.Compression.ZipArchive]::new($stream, [IO.Compression.ZipArchiveMode]::Create)
    try { $null = $zip.CreateEntry('../outside.txt') } finally { $zip.Dispose(); $stream.Dispose() }
    Assert-Rejected { Expand-VerifiedZip $unsafe (Get-FileHash $unsafe -Algorithm SHA256).Hash (Join-Path $fixture 'unsafe') } 'Unsafe'
    "PASS: $script:passed release/provenance/promotion guards. No network or deployment calls."
}
finally { Remove-Item -LiteralPath $fixture -Recurse -Force }
