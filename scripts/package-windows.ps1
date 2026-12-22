# Packages an already built and tested Windows release into the installer.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Push-Location (Split-Path $PSScriptRoot -Parent)
try {
    $bundle = Join-Path $PWD 'build/windows/x64/runner/Release'
    if (-not (Test-Path -LiteralPath (Join-Path $bundle 'music_time.exe'))) { throw 'Compile o Windows antes de empacotar.' }
    # Deploy portable native-asset references instead of build-machine paths.
    $nativeManifest = Join-Path $bundle 'data/flutter_assets/NativeAssetsManifest.json'
    Copy-Item -LiteralPath $nativeManifest -Destination (Join-Path $bundle 'native_assets.json') -Force
    if (-not (Test-Path -LiteralPath 'LICENSES/FLUTTER-NOTICES.txt') -or -not (Test-Path -LiteralPath 'THIRD_PARTY_NOTICES.md')) {
        throw 'Avisos das dependências ausentes.'
    }
    $vswhere = 'C:\Program Files (x86)\Microsoft Visual Studio\Installer\vswhere.exe'
    $visualStudio = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if (-not $visualStudio) { throw 'Toolchain C++ não encontrada.' }
    $redistRoot = Join-Path $visualStudio 'VC/Redist/MSVC'
    $version = Get-ChildItem -LiteralPath $redistRoot -Directory | Where-Object { $_.Name -match '^\d+\.\d+\.\d+$' } | Sort-Object { [version]$_.Name } -Descending | Select-Object -First 1
    if (-not $version) { throw 'Runtime redistribuível não encontrado.' }
    $runtime = Join-Path $version.FullName 'x64/Microsoft.VC143.CRT'
    Get-ChildItem -LiteralPath $runtime -Filter '*.dll' | Copy-Item -Destination $bundle
    $compilerPaths = @(
        (Join-Path $env:LOCALAPPDATA 'Programs/Inno Setup 6/ISCC.exe'),
        'C:\Program Files (x86)\Inno Setup 6\ISCC.exe',
        'C:\Program Files\Inno Setup 6\ISCC.exe'
    )
    $compiler = $compilerPaths | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
    if (-not $compiler) { throw 'Instale Inno Setup 6 para empacotar.' }
    $nativeProvenance = Get-Content 'release/native-provenance.json' -Raw | ConvertFrom-Json
    if ((Get-FileHash (Join-Path $bundle 'libmpv-2.dll')).Hash.ToLowerInvariant() -ne $nativeProvenance.sha256) {
        throw 'Biblioteca de áudio diferente da versão validada.'
    }
    Copy-Item -LiteralPath 'LICENSES' -Destination $bundle -Recurse -Force
    Copy-Item -LiteralPath 'THIRD_PARTY_NOTICES.md','LICENSE' -Destination $bundle -Force
    Copy-Item -LiteralPath 'release/native-provenance.json' -Destination (Join-Path $bundle 'LICENSES/native-provenance.json') -Force
    # The installer always has the version of the app inside it.
    $version = [regex]::Match((Get-Content 'pubspec.yaml' -Raw), '(?m)^version:\s*([0-9.]+)').Groups[1].Value
    if (-not $version) { throw 'Versao nao encontrada no pubspec.yaml.' }
    & $compiler "/DMyAppVersion=$version" installer/music_time.iss
    if ($LASTEXITCODE -ne 0) { throw 'Falha ao criar instalador.' }
    $installers = Get-ChildItem -Path 'dist' -Filter 'MusicTime-Setup-*.exe'
    $installers | ForEach-Object { "$((Get-FileHash $_.FullName).Hash.ToLowerInvariant())  $($_.Name)" } |
        Set-Content -Path 'dist/SHA256SUMS-windows.txt' -Encoding ascii
} finally {
    Pop-Location
}
