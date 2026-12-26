# The installer started by the app waits for it to close, installs by itself
# and opens the new version; when the app stays open, it changes nothing.
$ErrorActionPreference = 'Stop'
$setup = (Get-ChildItem dist/MusicTime-Setup-*.exe | Select-Object -First 1).FullName
$target = Join-Path $env:LOCALAPPDATA 'Programs/Music Time/music_time.exe'
if (Test-Path $target) { throw 'Already installed' }
$env:MUSIC_TIME_NULL_AUDIO = '1'
$log = Join-Path $env:TEMP 'music-time-setup.log'
function Update([int]$id, [int]$reopen) {
    Start-Process $setup -PassThru -ArgumentList '/SILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/SP-', "/WAITPID=$id", "/REOPEN=$reopen", "/LOG=$log"
}
$app = Start-Process pwsh -PassThru -ArgumentList '-NoProfile', '-Command', 'Start-Sleep 12'
$process = Update $app.Id 1
Start-Sleep 6
if ($process.HasExited -or (Test-Path $target)) { throw 'Did not wait for the app' }
if (-not $process.WaitForExit(120000)) { throw 'Did not finish' }
if ($process.ExitCode -ne 0 -or -not (Test-Path $target)) {
    Get-Content $log | Select-Object -Last 80
    throw "Not installed: $($process.ExitCode)"
}
Start-Sleep 5
$opened = Get-Process music_time -ErrorAction SilentlyContinue
if (-not $opened) { throw 'Did not open again' }
$opened | Stop-Process -Force
Start-Sleep 2
$process = Update 0 0
if (-not $process.WaitForExit(120000) -or $process.ExitCode -ne 0) { throw 'Second update failed' }
Start-Sleep 3
if (Get-Process music_time -ErrorAction SilentlyContinue) { throw 'Opened without being asked' }
& (Join-Path (Split-Path $target) 'unins000.exe') /VERYSILENT /SUPPRESSMSGBOXES /NORESTART
'The update waits, installs and opens the app again.'
