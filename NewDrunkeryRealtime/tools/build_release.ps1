param(
    [string]$Godot = 'D:\steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe',
    [string]$Output = '_artifact_work/release',
    [ValidateRange(1, 3600)][int]$RegressionTimeoutSeconds = 180,
    [ValidateRange(1, 600)][int]$StartupTimeoutSeconds = 120,
    [ValidateRange(0, 2)][int]$RegressionRetries = 1,
    [switch]$SkipRegressions
)

$ErrorActionPreference = 'Stop'
$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$RepositoryRoot = (Resolve-Path (Join-Path $ProjectRoot '..')).Path
$OutputPath = [IO.Path]::GetFullPath((Join-Path $ProjectRoot $Output))
$RegressionPath = Join-Path $OutputPath 'regressions'
$SmokePath = Join-Path $OutputPath 'native'
$GodotLog = Join-Path $OutputPath 'godot_export.log'
$NativeLog = Join-Path $SmokePath 'startup.log'
$ManifestPath = Join-Path $OutputPath 'release_manifest.json'
$Checks = [System.Collections.Generic.List[object]]::new()

New-Item -ItemType Directory -Force -Path $OutputPath, $SmokePath | Out-Null
$VersionLine = Get-Content -LiteralPath (Join-Path $ProjectRoot 'project.godot') | Where-Object { $_ -match '^config/version=' } | Select-Object -First 1
$Version = if ($VersionLine -match '"([^"]+)"') { $Matches[1] } else { 'dev' }
$Commit = try { (git -C $RepositoryRoot rev-parse --short HEAD 2>$null).Trim() } catch { 'nogit' }

function Add-Check([string]$Name, [bool]$Passed, [string]$Detail) {
    $Checks.Add([pscustomobject]@{ name = $Name; passed = $Passed; detail = $Detail })
    if (-not $Passed) { throw "Release check failed: $Name - $Detail" }
}

if (-not (Test-Path -LiteralPath $Godot -PathType Leaf)) { throw "Godot executable was not found: $Godot" }

if (-not $SkipRegressions) {
    $RegressionExit = 0
    $RegressionAttempts = [System.Collections.Generic.List[string]]::new()
    for ($Attempt = 0; $Attempt -le $RegressionRetries; $Attempt++) {
        $AttemptOutput = if ($Attempt -eq 0) { $RegressionPath } else { Join-Path $Output "regressions-retry-$Attempt" }
        & (Join-Path $PSScriptRoot 'run_regressions.ps1') -Godot $Godot -TimeoutSeconds $RegressionTimeoutSeconds -Output $AttemptOutput
        $RegressionExit = $LASTEXITCODE
        $RegressionAttempts.Add("attempt=$Attempt exit=$RegressionExit report=$(Join-Path $AttemptOutput 'report.json')")
        if ($RegressionExit -eq 0) { break }
    }
    Add-Check 'maintained regressions' ($RegressionExit -eq 0) ($RegressionAttempts -join '; ')
} else {
    $Checks.Add([pscustomobject]@{ name = 'maintained regressions'; passed = $false; detail = 'skipped by request' })
}

$exportArgs = '--headless --path "{0}" --export-release "Windows Desktop" --log-file "{1}"' -f $ProjectRoot, $GodotLog
$exportProcess = Start-Process -FilePath $Godot -ArgumentList $exportArgs -WorkingDirectory $ProjectRoot -WindowStyle Hidden -PassThru -Wait
$exportText = if (Test-Path -LiteralPath $GodotLog) { Get-Content -LiteralPath $GodotLog -Raw } else { '' }
Add-Check 'Godot release export' ($exportProcess.ExitCode -eq 0 -and $exportText -notmatch 'SCRIPT ERROR:|ERROR:|FAIL:') "exit=$($exportProcess.ExitCode)"

$Executable = Join-Path $RepositoryRoot 'NewDrunkeryRealtime.exe'
$Pack = Join-Path $RepositoryRoot 'NewDrunkeryRealtime.pck'
foreach ($FilePath in @($Executable, $Pack)) {
    Add-Check "export exists: $(Split-Path $FilePath -Leaf)" (Test-Path -LiteralPath $FilePath -PathType Leaf) $FilePath
    Add-Check "GitHub size limit: $(Split-Path $FilePath -Leaf)" ((Get-Item -LiteralPath $FilePath).Length -lt 100MB) "$((Get-Item -LiteralPath $FilePath).Length) bytes"
    Copy-Item -LiteralPath $FilePath -Destination $SmokePath -Force
}

$NativeArgs = '--quit-after 120 --log-file "{0}"' -f $NativeLog
$NativeProcess = Start-Process -FilePath (Join-Path $SmokePath 'NewDrunkeryRealtime.exe') -WorkingDirectory $SmokePath -ArgumentList $NativeArgs -WindowStyle Hidden -PassThru
if (-not $NativeProcess.WaitForExit($StartupTimeoutSeconds * 1000)) {
    $NativeProcess.Kill()
    Add-Check 'standalone native startup' $false 'timed out'
}
$NativeText = if (Test-Path -LiteralPath $NativeLog) { Get-Content -LiteralPath $NativeLog -Raw } else { '' }
Add-Check 'standalone native startup' ($NativeProcess.ExitCode -eq 0 -and $NativeText -notmatch 'SCRIPT ERROR:|ERROR:|FAIL:') "exit=$($NativeProcess.ExitCode)"

$Hashes = foreach ($FilePath in @($Executable, $Pack)) {
    $File = Get-Item -LiteralPath $FilePath
    $Hash = (Get-FileHash -LiteralPath $FilePath -Algorithm SHA256).Hash
    [pscustomobject]@{ file = $File.Name; bytes = $File.Length; sha256 = $Hash }
}
$Hashes | ForEach-Object { "{0}  {1}" -f $_.sha256, $_.file } | Set-Content -LiteralPath (Join-Path $OutputPath 'SHA256SUMS.txt') -Encoding ASCII
$Manifest = [pscustomobject]@{
    version = $Version
    commit = $Commit
    generated_at_utc = [DateTime]::UtcNow.ToString('o')
    project = $ProjectRoot
    checks = $Checks.ToArray()
    artifacts = $Hashes
}
$Manifest | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $ManifestPath -Encoding UTF8
Write-Output "RELEASE READY: $Version ($Commit)"
Write-Output "Manifest: $ManifestPath"
Get-Content -LiteralPath (Join-Path $OutputPath 'SHA256SUMS.txt')
