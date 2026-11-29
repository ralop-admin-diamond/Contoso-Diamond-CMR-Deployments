[CmdletBinding()]
param([Parameter(Mandatory)][string] $Executable, [string[]] $Arguments = @())
$ErrorActionPreference = 'Stop'
$stderrPath = [IO.Path]::GetTempFileName()
try {
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    $PSNativeCommandUseErrorActionPreference = $false
    try {
        $lines = & $Executable @Arguments 2> $stderrPath
        $exitCode = $LASTEXITCODE
    }
    finally { $ErrorActionPreference = $previous }
    $stdout = $lines -join [Environment]::NewLine
    $stderr = [IO.File]::ReadAllText($stderrPath)
    if ($exitCode -ne 0) { throw "$Executable failed (exit $exitCode): $stdout $stderr" }
    return $stdout
}
finally { Remove-Item -LiteralPath $stderrPath -Force }
