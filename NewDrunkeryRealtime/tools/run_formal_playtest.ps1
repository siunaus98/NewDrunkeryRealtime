param(
    [string]$Godot = 'D:\steam\steamapps\common\Godot Engine\godot.windows.opt.tools.64.exe',
    [int]$Seed = 20261202,
    [ValidateRange(1, 10)][int]$Days = 1,
    [ValidateSet(1, 2, 4)][int]$Speed = 1,
    [switch]$Combat
)

# Separate from the production main scene. No project settings or save data
# are rewritten. Fixed rendering/physics rates keep key edges reproducible.
$projectPath = Split-Path $PSScriptRoot -Parent
$outputPath = Join-Path (Split-Path $projectPath -Parent) 'outputs\formal_playtest'
New-Item -ItemType Directory -Force -Path $outputPath | Out-Null
$stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
$logPath = Join-Path $outputPath "$stamp.log"
$arguments = @(
    '--headless', '--fixed-fps', (60 * $Speed),
    '--path', ('"' + $projectPath + '"'),
    '--log-file', ('"' + $logPath + '"'),
    '--script', 'tools/validate_formal_input_playthrough.gd',
    '--', "--seed=$Seed", "--speed=$Speed", "--days=$Days"
)
if ($Combat) { $arguments += '--combat' }
$runner = Start-Process -FilePath $Godot -ArgumentList $arguments -WindowStyle Hidden -PassThru `
    -RedirectStandardOutput "$logPath.stdout" -RedirectStandardError "$logPath.stderr"
Write-Output "Formal playtest PID: $($runner.Id); log: $logPath"
if (-not $runner.WaitForExit(600000)) {
    # Stop only the process owned by this invocation.
    $runner.Kill()
    Write-Error 'Playtest timed out. The latest JSON checkpoint records incomplete coverage.'
    exit 2
}
Get-Content "$logPath.stdout"
Get-Content "$logPath.stderr"
exit $runner.ExitCode
