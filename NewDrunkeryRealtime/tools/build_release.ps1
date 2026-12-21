[CmdletBinding()]
param(
    [string]$Godot = 'D:\steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe',
    [string]$Output = '_artifact_work/release',
    [ValidateRange(1, 3600)][int]$RegressionTimeoutSeconds = 180,
    [ValidateRange(1, 600)][int]$StartupTimeoutSeconds = 120,
    [ValidateRange(1, 3600)][int]$ExportTimeoutSeconds = 600,
    [ValidateRange(0, 2)][int]$RegressionRetries = 0,
    [switch]$SkipRegressions
)

$ErrorActionPreference = 'Stop'
$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$RepositoryRoot = (Resolve-Path (Join-Path $ProjectRoot '..')).Path
$OutputPath = if ([IO.Path]::IsPathRooted($Output)) { [IO.Path]::GetFullPath($Output) } else { [IO.Path]::GetFullPath((Join-Path $ProjectRoot $Output)) }
$RunPath = Join-Path $OutputPath ('run-' + [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfff') + '-' + [Guid]::NewGuid().ToString('N').Substring(0, 6))
New-Item -ItemType Directory -Force -Path $RunPath | Out-Null
$SmokePath = Join-Path $RunPath 'native'
$ManifestPath = Join-Path $RunPath 'release_manifest.json'
$Checks = [System.Collections.Generic.List[object]]::new()
$Attempts = [System.Collections.Generic.List[object]]::new()
$Artifacts = @()
$SourceCommit = ''
$SourceTree = ''
$Version = ''
$Status = 'failed'
$Failure = ''
$ExitCode = 1

function Invoke-Git([string[]]$Arguments) {
    $result = & git -C $RepositoryRoot @Arguments 2>&1
    if ($LASTEXITCODE -ne 0) { throw "Git failed: $($result -join ' ')" }
    return ($result -join "`n").Trim()
}

function Assert-CleanSource {
    # Generated root artifacts are committed after the source commit. All other
    # tracked and untracked, non-ignored files must be clean, including tools/docs.
    $changes = Invoke-Git -Arguments @('status', '--porcelain=v1', '--untracked-files=all', '--', '.',
        ':(exclude)NewDrunkeryRealtime.exe', ':(exclude)NewDrunkeryRealtime.pck',
        ':(exclude)build_manifest.json', ':(exclude)SHA256SUMS.txt')
    if ($changes) { throw "Uncommitted source changes; commit them before building:`n$changes" }
}

function Add-Check([string]$Name, [bool]$Passed, [string]$Detail) {
    $Checks.Add([pscustomobject]@{ name = $Name; passed = $Passed; detail = $Detail })
    if (-not $Passed) { throw "Release check failed: $Name - $Detail" }
}

function Invoke-Bounded([string]$Executable, [string]$Arguments, [string]$Directory, [int]$Seconds) {
    $process = Start-Process -FilePath $Executable -ArgumentList $Arguments -WorkingDirectory $Directory -WindowStyle Hidden -PassThru
    try {
        if (-not $process.WaitForExit($Seconds * 1000)) {
            $process.Kill()
            $process.WaitForExit()
            throw "Process timed out after $Seconds seconds"
        }
        return $process.ExitCode
    } finally { $process.Dispose() }
}

try {
    Assert-CleanSource
    $SourceCommit = Invoke-Git -Arguments @('rev-parse', 'HEAD')
    $SourceTree = Invoke-Git -Arguments @('rev-parse', 'HEAD^{tree}')
    $VersionLine = Get-Content -LiteralPath (Join-Path $ProjectRoot 'project.godot') | Where-Object { $_ -match '^config/version=' } | Select-Object -First 1
    if ($VersionLine -notmatch '"([^"]+)"') { throw 'Missing project version' }
    $Version = $Matches[1]
    Add-Check 'clean source before build' $true $SourceCommit
    if (-not (Test-Path -LiteralPath $Godot -PathType Leaf)) { throw "Godot executable was not found: $Godot" }

    if (-not $SkipRegressions) {
        for ($Attempt = 0; $Attempt -le $RegressionRetries; $Attempt++) {
            $AttemptOutput = Join-Path $RunPath "regressions-$Attempt"
            & (Join-Path $PSScriptRoot 'run_regressions.ps1') -Godot $Godot -TimeoutSeconds $RegressionTimeoutSeconds -Output $AttemptOutput
            $RegressionExit = $LASTEXITCODE
            $ReportPath = Join-Path $AttemptOutput 'report.json'
            $Report = Get-Content -LiteralPath $ReportPath -Raw -Encoding UTF8 | ConvertFrom-Json
            $SuiteManifest = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'regression_suites.json') -Raw | ConvertFrom-Json
            $ExpectedSuites = @($SuiteManifest | ForEach-Object { $_.suite })
            $ActualSuites = @($Report.suites | ForEach-Object { $_.suite })
            $Complete = ($Report.total -eq $ExpectedSuites.Count -and $Report.passed -eq $Report.total -and
                @(Compare-Object $ExpectedSuites $ActualSuites).Count -eq 0 -and @($Report.suites | Where-Object { -not $_.passed }).Count -eq 0)
            $Attempts.Add([pscustomobject]@{ attempt = $Attempt; exit_code = $RegressionExit; report = $ReportPath; passed = ($RegressionExit -eq 0 -and $Complete) })
            if ($RegressionExit -eq 0 -and $Complete) { break }
        }
        Add-Check 'maintained regressions' $Attempts[$Attempts.Count - 1].passed "Attempts: $($Attempts.Count); reports retained in $RunPath"
    } else {
        $Checks.Add([pscustomobject]@{ name = 'maintained regressions'; passed = $null; detail = 'skipped; build is not release ready' })
    }

    $GodotLog = Join-Path $RunPath 'godot_export.log'
    $ExportArgs = '--headless --path "{0}" --export-release "Windows Desktop" --log-file "{1}"' -f $ProjectRoot, $GodotLog
    $ExportExit = Invoke-Bounded $Godot $ExportArgs $ProjectRoot $ExportTimeoutSeconds
    $ExportText = if (Test-Path -LiteralPath $GodotLog) { Get-Content -LiteralPath $GodotLog -Raw -Encoding UTF8 } else { '' }
    Add-Check 'Godot release export' ($ExportExit -eq 0 -and $ExportText.Length -gt 0 -and $ExportText -notmatch 'SCRIPT ERROR:|ERROR:|FAIL:') "exit=$ExportExit; log=$GodotLog"

    New-Item -ItemType Directory -Force -Path $SmokePath | Out-Null
    foreach ($FileName in @('NewDrunkeryRealtime.exe', 'NewDrunkeryRealtime.pck')) {
        $FilePath = Join-Path $RepositoryRoot $FileName
        Add-Check "export exists: $FileName" (Test-Path -LiteralPath $FilePath -PathType Leaf) $FilePath
        $File = Get-Item -LiteralPath $FilePath
        Add-Check "GitHub size limit: $FileName" ($File.Length -gt 0 -and $File.Length -lt 100MB) "$($File.Length) bytes"
        Copy-Item -LiteralPath $FilePath -Destination $SmokePath -Force
        $Artifacts += [pscustomobject]@{ file = $FileName; bytes = $File.Length; sha256 = (Get-FileHash -LiteralPath $FilePath -Algorithm SHA256).Hash }
    }

    $NativeLog = Join-Path $SmokePath 'startup.log'
    $NativeArgs = '--quit-after 120 --log-file "{0}"' -f $NativeLog
    $NativeExit = Invoke-Bounded (Join-Path $SmokePath 'NewDrunkeryRealtime.exe') $NativeArgs $SmokePath $StartupTimeoutSeconds
    $NativeText = if (Test-Path -LiteralPath $NativeLog) { Get-Content -LiteralPath $NativeLog -Raw -Encoding UTF8 } else { '' }
    Add-Check 'standalone native startup' ($NativeExit -eq 0 -and $NativeText.Length -gt 0 -and $NativeText -notmatch 'SCRIPT ERROR:|ERROR:|FAIL:') "exit=$NativeExit; log=$NativeLog"

    Assert-CleanSource
    Add-Check 'source commit unchanged during build' ((Invoke-Git -Arguments @('rev-parse', 'HEAD')) -eq $SourceCommit) $SourceCommit
    $Artifacts | ForEach-Object { "{0}  {1}" -f $_.sha256, $_.file } | Set-Content -LiteralPath (Join-Path $RunPath 'SHA256SUMS.txt') -Encoding ASCII
    if ($SkipRegressions) { $Status = 'unverified'; $ExitCode = 2 }
    elseif ($Attempts.Count -gt 1) { $Status = 'unstable'; $ExitCode = 2 }
    else { $Status = 'ready'; $ExitCode = 0 }
} catch {
    $Failure = $_.Exception.Message
    Write-Output "BUILD FAILED: $Failure"
} finally {
    $Manifest = [pscustomobject]@{
        schema_version = 2; version = $Version; source_commit = $SourceCommit; source_tree = $SourceTree
        status = $Status; release_ready = ($Status -eq 'ready'); failure = $Failure
        generated_at_utc = [DateTime]::UtcNow.ToString('o'); checks = $Checks.ToArray()
        regression_attempts = $Attempts.ToArray(); artifacts = $Artifacts
    }
    $Manifest | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $ManifestPath -Encoding UTF8
}

if ($Status -eq 'ready') {
    # Public manifest deliberately omits machine-local paths and logs.
    [pscustomobject]@{
        schema_version = 2; version = $Version; source_commit = $SourceCommit; source_tree = $SourceTree
        status = $Status; release_ready = $true; generated_at_utc = $Manifest.generated_at_utc; artifacts = $Artifacts
    } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $RepositoryRoot 'build_manifest.json') -Encoding UTF8
    Copy-Item -LiteralPath (Join-Path $RunPath 'SHA256SUMS.txt') -Destination (Join-Path $RepositoryRoot 'SHA256SUMS.txt') -Force
    Write-Output "RELEASE READY: $Version ($SourceCommit)"
} elseif ($Status -eq 'unverified') { Write-Output 'BUILD UNVERIFIED: regressions skipped; not release ready.' }
elseif ($Status -eq 'unstable') { Write-Output 'BUILD NEEDS REVIEW: regressions passed only after retry; not release ready.' }
Write-Output "Manifest: $ManifestPath"
exit $ExitCode
