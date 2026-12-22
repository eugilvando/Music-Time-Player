# Restores the pinned libmpv-2.dll from a published Music Time installer.
#
# windows/audio_runtime.cmake pins an mpv-winbuild daily archive. Upstream keeps
# those archives for about 30 days. The installer of every published release
# carries the very same libmpv-2.dll (Inno Setup stores files unchanged), so CI
# installs one into a scratch folder and takes the DLL; this script and
# audio_runtime.cmake both check it against the pinned SHA-256.
#
# The newest releases are tried first, pre-releases included, so no version in
# particular has to be kept: only one installer with the pinned DLL.
param(
  [string]$Tag = '',
  [string]$Repository = $env:GITHUB_REPOSITORY
)
$ErrorActionPreference = 'Stop'
if (-not $Repository) { $Repository = 'eugilvando/Music-Time-Player' }
$cmake = Get-Content (Join-Path $PSScriptRoot '..\windows\audio_runtime.cmake') -Raw
if ($cmake -notmatch 'MUSIC_TIME_MPV_DLL_SHA256 "([0-9a-f]{64})"') { throw 'Pinned DLL hash not found' }
$expected = $Matches[1]
$root = Join-Path ([IO.Path]::GetTempPath()) 'music-time-audio-runtime'
Remove-Item $root -Recurse -Force -ErrorAction SilentlyContinue
New-Item -ItemType Directory $root | Out-Null

function Get-Runtime([string]$From) {
  $work = Join-Path $root $From
  New-Item -ItemType Directory $work | Out-Null
  gh release download $From --repo $Repository --pattern 'MusicTime-Setup-*.exe' --dir $work | Out-Host
  if ($LASTEXITCODE -ne 0) { Write-Host "${From}: no installer"; return $null }
  $installer = Get-ChildItem $work -Filter 'MusicTime-Setup-*.exe' | Select-Object -First 1
  # Current Inno Setup installers are not readable by innoextract: install
  # silently into a scratch folder instead (per-user, no shortcuts, no launch).
  $app = Join-Path $work 'app'
  $process = Start-Process $installer.FullName -Wait -PassThru -ArgumentList @(
    '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/NOICONS', '/CURRENTUSER',
    "/DIR=`"$app`""
  )
  if ($process.ExitCode -ne 0) { Write-Host "${From}: the installer ended with $($process.ExitCode)"; return $null }
  $dll = Get-ChildItem $app -Recurse -Filter 'libmpv-2.dll' | Select-Object -First 1
  if (-not $dll) { Write-Host "${From}: libmpv-2.dll not found"; return $null }
  $actual = (Get-FileHash $dll.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
  if ($actual -ne $expected) { Write-Host "${From}: another libmpv-2.dll"; return $null }
  return $dll.FullName
}

$tags = if ($Tag) { @($Tag) } else {
  @(gh api "repos/$Repository/releases?per_page=30" --jq '.[] | select(.draft | not) | select(any(.assets[]; .name | startswith("MusicTime-Setup-"))) | .tag_name')
}
if ($LASTEXITCODE -ne 0) { throw 'Could not list the releases' }
$target = Join-Path $root 'libmpv-2.dll'
foreach ($candidate in $tags | Select-Object -First 6) {
  $found = Get-Runtime $candidate
  if (-not $found) { continue }
  Copy-Item $found $target
  Write-Host "Audio runtime restored from $candidate ($expected)"
  if ($env:GITHUB_ENV) { "MUSIC_TIME_MPV_DLL=$target" | Out-File $env:GITHUB_ENV -Append -Encoding utf8 }
  exit 0
}
throw "No release with the pinned libmpv-2.dll among: $($tags -join ', ')"
