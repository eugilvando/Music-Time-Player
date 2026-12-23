# Opens the packaged app in the tray, as it is when it starts with Windows, and
# then opens a song with it, as when a file is double-clicked.
param([Parameter(Mandatory=$true)][string]$Executable)
$ErrorActionPreference = 'Stop'
Add-Type -Namespace MusicTime -Name Native -MemberDefinition @'
[DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern System.IntPtr FindWindowW(string c, string t);
[DllImport("user32.dll")] public static extern bool IsWindowVisible(System.IntPtr h);
'@
$folder = Join-Path $env:TEMP 'music_time_validation_profile'
New-Item -ItemType Directory -Force -Path $folder | Out-Null
$log = Join-Path $folder 'windows_diagnostics.log'
if (Test-Path $log) { Remove-Item $log }
$song = Join-Path $folder 'aberta com espaço.wav'
$size = 8000 * 2 * 30
$writer = [IO.BinaryWriter]::new([IO.File]::Create($song))
try {
  $writer.Write([Text.Encoding]::ASCII.GetBytes('RIFF')); $writer.Write([int](36 + $size))
  $writer.Write([Text.Encoding]::ASCII.GetBytes('WAVEfmt ')); $writer.Write([int]16)
  $writer.Write([int16]1); $writer.Write([int16]1); $writer.Write([int]8000); $writer.Write([int]16000)
  $writer.Write([int16]2); $writer.Write([int16]16); $writer.Write([Text.Encoding]::ASCII.GetBytes('data'))
  $writer.Write([int]$size); $writer.Write([byte[]]::new($size))
} finally { $writer.Dispose() }
function Wait-Event([string]$name, [int]$seconds = 60) {
  $deadline = [DateTime]::UtcNow.AddSeconds($seconds)
  do {
    Start-Sleep -Milliseconds 500
    if ((Test-Path $log) -and ((Get-Content $log -Raw) -match $name)) { return }
  } until ([DateTime]::UtcNow -ge $deadline)
  if (Test-Path $log) { Get-Content $log }
  throw "Missing event: $name"
}
function Test-Shown {
  $window = [MusicTime.Native]::FindWindowW('FLUTTER_RUNNER_WIN32_WINDOW', 'Music Time (Validacao)')
  if ($window -eq [IntPtr]::Zero) { throw 'Window missing' }
  return [MusicTime.Native]::IsWindowVisible($window)
}
$env:MUSIC_TIME_NULL_AUDIO = '1'
$app = Start-Process -FilePath $Executable -ArgumentList @('--validation-profile', '--tray') -PassThru
try {
  Wait-Event 'started_in_tray'
  Start-Sleep -Seconds 2
  if (Test-Shown) { throw 'The window opened with the system' }
  'Started in the tray: OK'
  $second = Start-Process -FilePath $Executable -ArgumentList @('--validation-profile', ('"' + $song + '"')) -PassThru -Wait
  if ($second.ExitCode -ne 0) { throw "Second launch: $($second.ExitCode)" }
  Wait-Event 'files_opened_1'
  Start-Sleep -Seconds 1
  if (-not (Test-Shown)) { throw 'The window did not come back' }
  'Song opened with the app: OK'
} finally {
  if (-not $app.HasExited) { $app.Kill() }
}
