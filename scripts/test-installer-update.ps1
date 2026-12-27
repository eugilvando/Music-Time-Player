# The installer started by the app waits for it to close, installs by itself
# and opens the new version; when the app stays open, it changes nothing.
$ErrorActionPreference = 'Stop'
$setup = (Get-ChildItem dist/MusicTime-Setup-*.exe | Select-Object -First 1).FullName
# The installer updates the copy that is already there, wherever it is.
$folder = Join-Path $env:LOCALAPPDATA 'Programs/Music Time'
$known = Get-ItemProperty 'HKCU:/Software/Microsoft/Windows/CurrentVersion/Uninstall/MusicTime.Experimental_is1' -ErrorAction SilentlyContinue
if ($known) { $folder = $known.InstallLocation }
$target = Join-Path $folder 'music_time.exe'
"Folder: $folder"
# The program file alone may be equal in two versions; the Dart code never is.
$code = Join-Path $folder 'data/app.so'
function Code { if (Test-Path $code) { (Get-FileHash $code).Hash } else { '' } }
# On main the copy that is there may be this same version, already published:
# one more byte at its end makes it another file, which has to be replaced.
if (Test-Path $code) { Add-Content -LiteralPath $code -Value ([byte]0) -AsByteStream }
$before = Code
$env:MUSIC_TIME_NULL_AUDIO = '1'
$log = Join-Path $env:TEMP 'music-time-setup.log'
function Update([int]$id, [int]$reopen) {
    Start-Process $setup -PassThru -ArgumentList '/SILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/SP-', "/WAITPID=$id", "/REOPEN=$reopen", "/LOG=$log"
}
$app = Start-Process pwsh -PassThru -ArgumentList '-NoProfile', '-Command', 'Start-Sleep 12'
$process = Update $app.Id 1
Start-Sleep 6
if ($process.HasExited -or (Code) -ne $before) { throw 'Did not wait for the app' }
if (-not $process.WaitForExit(120000)) { throw 'Did not finish' }
if ($process.ExitCode -ne 0 -or -not (Test-Path $target) -or (Code) -eq $before) {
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
