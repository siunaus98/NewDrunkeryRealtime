[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$RepositoryRoot = (Resolve-Path (Join-Path $ProjectRoot '..')).Path
$FixtureRoot = Join-Path $ProjectRoot ('_artifact_work/delivery-contract-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Force -Path $FixtureRoot | Out-Null
$Utf8 = [Text.UTF8Encoding]::new($false)
$Compiler = Join-Path $env:WINDIR 'Microsoft.NET/Framework64/v4.0.30319/csc.exe'
$FakeSource = @'
using System;
using System.IO;
using System.Reflection;
class FixtureEngine {
    static string Value(string[] args, string key) {
        int i = Array.IndexOf(args, key);
        return i >= 0 && i + 1 < args.Length ? args[i + 1] : "";
    }
    static int Main(string[] args) {
        string project = Value(args, "--path");
        string log = Value(args, "--log-file");
        if (log != "") { Directory.CreateDirectory(Path.GetDirectoryName(log)); File.WriteAllText(log, "Fixture engine started\n"); }
        if (project == "") return 0;
        string root = Directory.GetParent(project).FullName;
        string artifacts = Path.Combine(root, "artifacts");
        string mode = File.ReadAllText(Path.Combine(artifacts, "mode.txt")).Trim();
        if (Array.IndexOf(args, "--script") >= 0) {
            string marker = Path.Combine(artifacts, "attempted");
            if ((mode == "retry" && !File.Exists(marker)) || mode == "fail") {
                File.WriteAllText(marker, "1"); Console.WriteLine("FAIL: intentional contract probe");
            } else Console.WriteLine("PASS: contract probe");
        }
        if (Array.IndexOf(args, "--export-release") >= 0) {
            File.Copy(Assembly.GetExecutingAssembly().Location, Path.Combine(root, "NewDrunkeryRealtime.exe"), true);
            File.WriteAllText(Path.Combine(root, "NewDrunkeryRealtime.pck"), "Fixture PCK");
            if (mode == "mutate") File.WriteAllText(Path.Combine(project, "changed-during-build.txt"), "changed");
        }
        return 0;
    }
}
'@
$SourcePath = Join-Path $FixtureRoot 'FixtureEngine.cs'
[IO.File]::WriteAllText($SourcePath, $FakeSource, $Utf8)
$EnginePath = Join-Path $FixtureRoot 'FixtureEngine.exe'
& $Compiler /nologo /target:exe "/out:$EnginePath" $SourcePath
if ($LASTEXITCODE -ne 0) { throw 'Fixture engine compilation failed' }
$Rows = @()
foreach ($Mode in @('ready', 'skip', 'retry', 'fail', 'mutate', 'dirty', 'untracked')) {
    $CaseRoot = Join-Path $FixtureRoot $Mode
    $CaseProject = Join-Path $CaseRoot 'NewDrunkeryRealtime'
    $CaseTools = Join-Path $CaseProject 'tools'
    New-Item -ItemType Directory -Force -Path $CaseTools, (Join-Path $CaseRoot 'artifacts') | Out-Null
    foreach ($Name in @('build_release.ps1', 'run_regressions.ps1')) {
        Copy-Item -LiteralPath (Join-Path $PSScriptRoot $Name) -Destination $CaseTools
    }
    [IO.File]::WriteAllText((Join-Path $CaseTools 'regression_suites.json'), '[{"suite":"validate_probe","category":"fixture"}]', $Utf8)
    [IO.File]::WriteAllText((Join-Path $CaseTools 'validate_probe.gd'), '# fixture', $Utf8)
    [IO.File]::WriteAllText((Join-Path $CaseProject 'project.godot'), "[application]`nconfig/version=`"contract-test`"`n", $Utf8)
    [IO.File]::WriteAllText((Join-Path $CaseRoot '.gitignore'), "artifacts/`n_artifact_work/`n", $Utf8)
    [IO.File]::WriteAllText((Join-Path $CaseRoot 'artifacts/mode.txt'), $Mode, $Utf8)
    & git -C $CaseRoot init --quiet
    & git -C $CaseRoot add .
    & git -C $CaseRoot -c user.name=DeliveryTest -c user.email=test@localhost commit --quiet -m fixture
    if ($LASTEXITCODE -ne 0) { throw 'Fixture source commit failed' }
    if ($Mode -eq 'dirty') { Add-Content -LiteralPath (Join-Path $CaseProject 'project.godot') -Value '# uncommitted' }
    if ($Mode -eq 'untracked') { [IO.File]::WriteAllText((Join-Path $CaseProject 'untracked.gd'), '# uncommitted', $Utf8) }
    $Output = Join-Path $CaseRoot 'artifacts/results with spaces'
    $Arguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', (Join-Path $CaseTools 'build_release.ps1'), '-Godot', $EnginePath, '-Output', $Output)
    if ($Mode -eq 'skip') { $Arguments += '-SkipRegressions' }
    if ($Mode -eq 'retry') { $Arguments += @('-RegressionRetries', '1') }
    $Text = & powershell.exe @Arguments 2>&1
    $Code = $LASTEXITCODE
    $ManifestPath = Get-ChildItem -LiteralPath $Output -Filter release_manifest.json -Recurse | Select-Object -First 1 -ExpandProperty FullName
    $Manifest = Get-Content -LiteralPath $ManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
    $ExpectedStatus = switch ($Mode) { 'ready' { 'ready' } 'skip' { 'unverified' } 'retry' { 'unstable' } default { 'failed' } }
    $ExpectedExit = switch ($Mode) { 'ready' { 0 } 'skip' { 2 } 'retry' { 2 } default { 1 } }
    if ($Code -ne $ExpectedExit -or $Manifest.status -ne $ExpectedStatus -or $Manifest.release_ready -ne ($Mode -eq 'ready')) {
        $Text | Write-Output
        throw "Incorrect result for ${Mode}: code=$Code status=$($Manifest.status)"
    }
    if ($Mode -ne 'ready' -and ($Text -join "`n") -match 'RELEASE READY:') { throw 'False RELEASE READY output' }
    if ((Test-Path -LiteralPath (Join-Path $CaseRoot 'build_manifest.json')) -ne ($Mode -eq 'ready')) { throw 'Unverified public manifest was published' }
    if ($Mode -eq 'retry' -and $Manifest.regression_attempts.Count -ne 2) { throw 'Retry history was lost' }
    if ($Mode -in @('dirty', 'untracked') -and (Test-Path -LiteralPath (Join-Path $CaseRoot 'NewDrunkeryRealtime.exe'))) { throw 'Dirty build exported artifacts' }
    $Rows += [pscustomobject]@{ case = $Mode; passed = $true; status = $Manifest.status; exit_code = $Code }
    Write-Output "CONTRACT PASS: $Mode ($ExpectedStatus, exit $Code)"
}
$Rows | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $FixtureRoot 'report.json') -Encoding UTF8
Write-Output "DELIVERY CONTRACT: $($Rows.Count)/$($Rows.Count) passed; $FixtureRoot/report.json"
