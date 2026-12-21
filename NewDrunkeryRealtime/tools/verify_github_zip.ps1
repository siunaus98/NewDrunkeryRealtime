[CmdletBinding()]
param(
    [string]$Repository = 'siunaus98/NewDrunkeryRealtime',
    [string]$Branch = 'main',
    [string]$Output = '_artifact_work/github-verification',
    [ValidateRange(1, 600)][int]$StartupTimeoutSeconds = 120
)

$ErrorActionPreference = 'Stop'
$ProjectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$RepositoryRoot = (Resolve-Path (Join-Path $ProjectRoot '..')).Path
$OutputBase = if ([IO.Path]::IsPathRooted($Output)) { $Output } else { Join-Path $ProjectRoot $Output }
$RunPath = Join-Path $OutputBase ('run-' + [DateTime]::UtcNow.ToString('yyyyMMddTHHmmssfff') + '-' + [Guid]::NewGuid().ToString('N').Substring(0, 6))
New-Item -ItemType Directory -Force -Path $RunPath | Out-Null
$Report = [ordered]@{ passed = $false; repository = $Repository; branch = $Branch; archive_commit = ''; source_commit = ''; version = ''; checks = @(); failure = '' }
$ExitCode = 1

function Invoke-Git([string[]]$Arguments) {
    $result = & git -C $RepositoryRoot @Arguments 2>&1
    if ($LASTEXITCODE -ne 0) { throw "Git failed: $($result -join ' ')" }
    return ($result -join "`n").Trim()
}

function Get-EntryHash($Entry) {
    $stream = $Entry.Open()
    $hash = [Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($hash.ComputeHash($stream)).Replace('-', '') }
    finally { $stream.Dispose(); $hash.Dispose() }
}

try {
    if ($Repository -notmatch '^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$') { throw 'Invalid GitHub repository' }
    if ($Branch -notmatch '^[A-Za-z0-9_./-]+$') { throw 'Invalid branch' }
    $Head = Invoke-Git -Arguments @('rev-parse', 'HEAD')
    $Changes = Invoke-Git -Arguments @('status', '--porcelain=v1', '--untracked-files=all')
    if ($Changes) { throw 'Commit all local files before remote verification' }
    $Remote = Invoke-Git -Arguments @('ls-remote', "https://github.com/$Repository.git", "refs/heads/$Branch")
    if ($Remote -notmatch '^([0-9a-f]{40})\s') { throw 'Remote branch was not found' }
    $RemoteCommit = $Matches[1]
    if ($Head -ne $RemoteCommit) { throw "Remote branch differs from local HEAD: $RemoteCommit != $Head" }
    $Report.archive_commit = $RemoteCommit
    $ArchivePath = Join-Path $RunPath 'github.zip'
    $Url = "https://github.com/$Repository/archive/$RemoteCommit.zip"
    & curl.exe --fail --location --retry 2 --connect-timeout 20 --max-time 300 --silent --show-error --output $ArchivePath $Url
    if ($LASTEXITCODE -ne 0) { throw 'Public GitHub archive download failed' }

    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $Archive = [IO.Compression.ZipFile]::OpenRead($ArchivePath)
    try {
        $Prefix = ($Repository.Split('/')[1]) + "-$RemoteCommit/"
        $ManifestEntry = $Archive.GetEntry($Prefix + 'build_manifest.json')
        if ($null -eq $ManifestEntry) { throw 'ZIP is missing build_manifest.json' }
        $Reader = [IO.StreamReader]::new($ManifestEntry.Open(), [Text.Encoding]::UTF8)
        try { $Manifest = $Reader.ReadToEnd() | ConvertFrom-Json } finally { $Reader.Dispose() }
        if ($Manifest.schema_version -ne 2 -or $Manifest.status -ne 'ready' -or $Manifest.release_ready -ne $true) { throw 'ZIP is not marked release ready' }
        $Source = [string]$Manifest.source_commit
        if ($Source -notmatch '^[0-9a-f]{40}$') { throw 'Invalid source commit' }
        $Report.source_commit = $Source
        $Report.version = $Manifest.version
        [void](Invoke-Git -Arguments @('merge-base', '--is-ancestor', $Source, $Head))
        $SourceTree = Invoke-Git -Arguments @('rev-parse', "$Source`^{tree}")
        if ($SourceTree -ne $Manifest.source_tree) { throw 'Source tree does not match source commit' }
        [void](Invoke-Git -Arguments @('diff', '--exit-code', $Source, $Head, '--', '.',
            ':(exclude)NewDrunkeryRealtime.exe', ':(exclude)NewDrunkeryRealtime.pck',
            ':(exclude)build_manifest.json', ':(exclude)SHA256SUMS.txt'))
        $Report.checks += 'source commit is an ancestor; only generated delivery files changed since source build'

        foreach ($Relative in @('build_manifest.json', 'SHA256SUMS.txt', 'NewDrunkeryRealtime/project.godot')) {
            $Entry = $Archive.GetEntry($Prefix + $Relative)
            if ($null -eq $Entry) { throw "ZIP is missing metadata: $Relative" }
            $Reader = [IO.StreamReader]::new($Entry.Open(), [Text.Encoding]::UTF8)
            try { $RemoteText = $Reader.ReadToEnd().Replace("`r`n", "`n") } finally { $Reader.Dispose() }
            $LocalText = [IO.File]::ReadAllText((Join-Path $RepositoryRoot $Relative)).Replace("`r`n", "`n")
            if ($RemoteText -ne $LocalText) {
                throw "ZIP metadata differs from local verified commit: $Relative"
            }
        }
        $ArtifactNames = @($Manifest.artifacts | ForEach-Object { $_.file })
        if (@(Compare-Object @('NewDrunkeryRealtime.exe', 'NewDrunkeryRealtime.pck') $ArtifactNames).Count -ne 0 -or $ArtifactNames.Count -ne 2) { throw 'Unexpected artifacts in manifest' }
        $NativePath = Join-Path $RunPath 'native'
        New-Item -ItemType Directory -Force -Path $NativePath | Out-Null
        foreach ($Artifact in $Manifest.artifacts) {
            $Entry = $Archive.GetEntry($Prefix + $Artifact.file)
            if ($null -eq $Entry -or $Entry.Length -ne $Artifact.bytes -or $Entry.Length -le 0 -or $Entry.Length -ge 100MB) { throw "Missing or invalid artifact: $($Artifact.file)" }
            $Hash = Get-EntryHash $Entry
            $LocalHash = (Get-FileHash -LiteralPath (Join-Path $RepositoryRoot $Artifact.file) -Algorithm SHA256).Hash
            if ($Hash -ne $Artifact.sha256 -or $Hash -ne $LocalHash) { throw "ZIP artifact hash mismatch: $($Artifact.file)" }
            [IO.Compression.ZipFileExtensions]::ExtractToFile($Entry, (Join-Path $NativePath $Artifact.file), $false)
            $Report.checks += "downloaded $($Artifact.file): size and SHA-256 match manifest and local build"
        }
    } finally { $Archive.Dispose() }

    $LogPath = Join-Path $NativePath 'startup.log'
    $Arguments = '--quit-after 120 --log-file "{0}"' -f $LogPath
    $Process = Start-Process -FilePath (Join-Path $NativePath 'NewDrunkeryRealtime.exe') -WorkingDirectory $NativePath -ArgumentList $Arguments -WindowStyle Hidden -PassThru
    try {
        if (-not $Process.WaitForExit($StartupTimeoutSeconds * 1000)) { $Process.Kill(); $Process.WaitForExit(); throw 'Downloaded EXE startup timed out' }
        if ($Process.ExitCode -ne 0) { throw "Downloaded EXE startup failed: $($Process.ExitCode)" }
    } finally { $Process.Dispose() }
    $Log = Get-Content -LiteralPath $LogPath -Raw -Encoding UTF8
    if (-not $Log -or $Log -match 'SCRIPT ERROR:|ERROR:|FAIL:') { throw 'Downloaded EXE startup log contains errors' }
    $Report.checks += 'downloaded EXE/PCK start independently without project source'
    $Report.passed = $true
    $ExitCode = 0
} catch {
    $Report.failure = $_.Exception.Message
    Write-Output "GITHUB ZIP VERIFICATION FAILED: $($Report.failure)"
} finally {
    $Report | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $RunPath 'report.json') -Encoding UTF8
}
if ($Report.passed) { Write-Output "GITHUB ZIP VERIFIED: $($Report.version) ($($Report.archive_commit))" }
Write-Output "Report: $(Join-Path $RunPath 'report.json')"
exit $ExitCode
