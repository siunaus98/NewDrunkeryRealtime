param([string[]]$Tests = @('validate_boss_assembly_revision', 'validate_assembly_bays', 'validate_assembly_maturity', 'validate_assembly_plate_storage', 'validate_assembly_transfer', 'validate_recipe_catalog_revision', 'validate_recipe_workload_economy', 'validate_kitchen_redesign', 'validate_service_difficulty_revision', 'validate_tutorial_all_lessons_input', 'validate_all_boss_encounters', 'validate_service_rewards_and_recipe_icons'))
$ErrorActionPreference = 'Stop'
$project = Split-Path $PSScriptRoot -Parent
$exe = 'D:/steam/steamapps/common/Godot Engine/godot.windows.opt.tools.64.exe'
$outDir = Join-Path $project '_artifact_work/boss_assembly_20261207'
New-Item -ItemType Directory -Force $outDir | Out-Null
foreach ($test in $Tests) {
    if (-not (Test-Path (Join-Path $PSScriptRoot "$test.gd"))) { throw "Test script does not exist: $test" }
    $p = Start-Process -FilePath $exe -ArgumentList @('--headless','--path',"`"$project`"",'--script',"res://tools/$test.gd",'--log-file',"`"$outDir/$test.log`"") -PassThru -WindowStyle Hidden -RedirectStandardOutput "$outDir/$test.out" -RedirectStandardError "$outDir/$test.err"
    $processHandle = $p.Handle
    if (-not $p.WaitForExit(180000)) {
        Stop-Process -Id $p.Id
        Write-Output "$test TIMEOUT"
    } else {
        Write-Output "$test EXIT=$($p.ExitCode)"
    }
    Get-Content "$outDir/$test.out" | Select-Object -Last 4
    Get-Content "$outDir/$test.err" | Select-Object -First 12
}
