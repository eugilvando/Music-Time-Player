# Restores the pinned libmpv-2.dll from a published Music Time installer.
#
# windows/audio_runtime.cmake pins an mpv-winbuild daily archive. Upstream keeps
# those archives for about 30 days and the mirror lived on the v3.0.11 release,
# which was removed. The installer of a published release carries the very same
# libmpv-2.dll (Inno Setup stores files unchanged), so CI installs it into a
# scratch folder and takes the DLL; this script and audio_runtime.cmake both
# check it against the pinned SHA-256.
param(
  [string]$Tag = 'v4.0.0',
  [string]$Repository = $env:GITHUB_REPOSITORY
)
$ErrorActionPreference = 'Stop'
if (-not $Repository) { $Repository = 'eugilvando/Music-Time-Player' }
$cmake = Get-Content (Join-Path $PSScriptRoot '..\windows\audio_runtime.cmake') -Raw
if ($cmake -notmatch 'MUSIC_TIME_MPV_DLL_SHA256 "([0-9a-f]{64})"') { throw 'Pinned DLL hash not found' }
$expected = $Matches[1]
$work = Join-Path ([IO.Path]::GetTempPath()) 'music-time-audio-runtime'
Remove-Item $work -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory $work | Out-Null
gh release download $Tag --repo $Repository --pattern 'MusicTime-Setup-*.exe' --dir $work
if ($LASTEXITCODE -ne 0) { throw "Could not download the $Tag installer" }
$installer = Get-ChildItem $work -Filter 'MusicTime-Setup-*.exe' | Select-Object -First 1
# Current Inno Setup installers are not readable by innoextract: install
# silently into a scratch folder instead (per-user, no shortcuts, no launch).
$app = Join-Path $work 'app'
$process = Start-Process $installer.FullName -Wait -PassThru -ArgumentList @(
  '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/NOICONS', '/CURRENTUSER',
  "/DIR=`"$app`""
)
if ($process.ExitCode -ne 0) { throw "The $Tag installer ended with $($process.ExitCode)" }
$dll = Get-ChildItem $app -Recurse -Filter 'libmpv-2.dll' | Select-Object -First 1
if (-not $dll) { throw 'libmpv-2.dll not found in the installer' }
$actual = (Get-FileHash $dll.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
if ($actual -ne $expected) { throw "libmpv-2.dll from $Tag does not match the pinned hash" }
$target = Join-Path $work 'libmpv-2.dll'
Copy-Item $dll.FullName $target
Write-Host "Audio runtime restored from $Tag ($actual)"
if ($env:GITHUB_ENV) { "MUSIC_TIME_MPV_DLL=$target" | Out-File $env:GITHUB_ENV -Append -Encoding utf8 }
