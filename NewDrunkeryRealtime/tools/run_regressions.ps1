param(
    [string]$Godot = 'D:\steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe',
    [string[]]$Suites,
    [ValidateRange(1, 3600)][int]$TimeoutSeconds = 180,
    [string]$Output = '_artifact_work/regressions',
    [switch]$List
)

$ErrorActionPreference = 'Stop'
$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$Manifest = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'regression_suites.json') -Raw | ConvertFrom-Json
$DefaultSuites = @($Manifest | ForEach-Object { $_.suite })
if ($List) {
    $Manifest | Format-Table category, suite -AutoSize
    exit 0
}
if ($null -eq $Suites -or $Suites.Count -eq 0) { $Suites = $DefaultSuites }
foreach ($suite in $Suites) {
    if ($suite -notmatch '^(audit_resources|validate_[A-Za-z0-9_]+)$') { throw "Invalid suite name: $suite" }
}

if (-not (Test-Path -LiteralPath $Godot -PathType Leaf)) { throw "Godot executable was not found: $Godot" }
$OutputPath = if ([IO.Path]::IsPathRooted($Output)) {
    [IO.Path]::GetFullPath($Output)
} else {
    [IO.Path]::GetFullPath((Join-Path $ProjectRoot $Output))
}
New-Item -ItemType Directory -Force -Path $OutputPath | Out-Null
$rows = [System.Collections.Generic.List[object]]::new()
$totalTimer = [Diagnostics.Stopwatch]::StartNew()

foreach ($suite in $Suites) {
    $scriptPath = Join-Path $ProjectRoot "tools/$suite.gd"
    if (-not (Test-Path -LiteralPath $scriptPath -PathType Leaf)) {
        $rows.Add([pscustomobject]@{ suite = $suite; passed = $false; exit_code = 'missing'; seconds = 0; errors = @('script not found'); log = '' })
        Write-Output ("{0}  MISSING" -f $suite)
        continue
    }
    $category = @($Manifest | Where-Object suite -eq $suite | ForEach-Object category) -join ''
    if (-not $category) { $category = 'specialist' }
    $logPath = Join-Path $OutputPath "$suite.log"
    $engineLog = Join-Path $OutputPath "$suite.engine.log"
    $arguments = '--headless --path "{0}" --log-file "{1}" --script "tools/{2}.gd"' -f $ProjectRoot, $engineLog, $suite
    $timer = [Diagnostics.Stopwatch]::StartNew()
    $startInfo = [Diagnostics.ProcessStartInfo]::new()
    $startInfo.FileName = $Godot
    $startInfo.Arguments = $arguments
    $startInfo.WorkingDirectory = $ProjectRoot
    $startInfo.UseShellExecute = $false
    $startInfo.CreateNoWindow = $true
    $startInfo.RedirectStandardOutput = $true
    $startInfo.RedirectStandardError = $true
    $startInfo.StandardOutputEncoding = [Text.Encoding]::UTF8
    $startInfo.StandardErrorEncoding = [Text.Encoding]::UTF8
    $process = [Diagnostics.Process]::new()
    $process.StartInfo = $startInfo
    Write-Output "[$category] $suite"
    try {
        [void]$process.Start()
        $stdoutTask = $process.StandardOutput.ReadToEndAsync()
        $stderrTask = $process.StandardError.ReadToEndAsync()
        if ($process.WaitForExit($TimeoutSeconds * 1000)) {
            $exitCode = $process.ExitCode
        } else {
            $process.Kill()
            $process.WaitForExit()
            $exitCode = 'timeout'
        }
        $combined = $stdoutTask.GetAwaiter().GetResult() + "`n" + $stderrTask.GetAwaiter().GetResult()
    } catch {
        $exitCode = 'launch_error'
        $combined = "ERROR: $($_.Exception.Message)"
    } finally { $process.Dispose() }
    $seconds = [math]::Round($timer.Elapsed.TotalSeconds, 2)
    $combined | Set-Content -LiteralPath $logPath -Encoding UTF8
    $errors = @($combined -split "`r?`n" | Where-Object { $_ -match 'SCRIPT ERROR:|ERROR:|FAIL:|Assertion failed' -and $_ -notmatch 'resources still in use at exit' })
    $cleanup = @($combined -split "`r?`n" | Where-Object { $_ -match 'resources still in use at exit|ObjectDB instances leaked' })
    $passed = ($exitCode -eq 0 -and $errors.Count -eq 0)
    $rows.Add([pscustomobject]@{ suite = $suite; category = $category; passed = $passed; exit_code = $exitCode; seconds = $seconds; errors = $errors; cleanup_warnings = $cleanup; log = $logPath })
    Write-Output ("{0}  {1}  {2}s" -f $suite, ($(if ($passed) { 'PASS' } else { 'FAIL' })), $seconds)
}

$report = [pscustomobject]@{ suites = $rows.ToArray(); passed = @($rows | Where-Object passed).Count; total = $rows.Count; seconds = [math]::Round($totalTimer.Elapsed.TotalSeconds, 2) }
$reportPath = Join-Path $OutputPath 'report.json'
$report | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $reportPath -Encoding UTF8
Write-Output ("PLAYTEST REGRESSIONS: {0}/{1} passed" -f $report.passed, $report.total)
Write-Output "Report: $reportPath"
if ($report.passed -ne $report.total) { exit 1 }
exit 0
