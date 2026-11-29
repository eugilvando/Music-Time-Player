param([string]$FlutterSdk = $env:FLUTTER_ROOT)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
Push-Location (Split-Path $PSScriptRoot -Parent)
try {
    if (-not $FlutterSdk) {
        $command = Get-Command flutter.bat -ErrorAction Stop
        $FlutterSdk = Split-Path (Split-Path $command.Source -Parent) -Parent
    }
    $flutter = Join-Path $FlutterSdk 'bin/flutter.bat'
    $dart = Join-Path $FlutterSdk 'bin/dart.bat'
    function Invoke-CheckedFlutter {
        param([string[]]$Arguments)
        & $flutter @Arguments
        if ($LASTEXITCODE -ne 0) { throw "Flutter falhou: $($Arguments -join ' ')" }
    }
    Invoke-CheckedFlutter @('pub', 'get')
    & $dart format --output=none --set-exit-if-changed test/support tool
    if ($LASTEXITCODE -ne 0) { throw 'Formatação pendente nas ferramentas públicas.' }
    & $dart analyze --fatal-infos
    if ($LASTEXITCODE -ne 0) { throw 'Análise estática falhou.' }
    Invoke-CheckedFlutter @('build', 'windows', '--release')
    $bundle = Join-Path $PWD 'build/windows/x64/runner/Release'
    # Deploy portable native-asset references instead of build-machine paths.
    $nativeManifest = Join-Path $bundle 'data/flutter_assets/NativeAssetsManifest.json'
    Copy-Item -LiteralPath $nativeManifest -Destination (Join-Path $bundle 'native_assets.json') -Force
    $previousPath = $env:PATH
    $previousLibmpv = [Environment]::GetEnvironmentVariable('MUSIC_TIME_LIBMPV', 'Process')
    try {
        $env:MUSIC_TIME_LIBMPV = Join-Path $bundle 'libmpv-2.dll'
        $env:PATH = $bundle + ';' + $env:PATH
        Invoke-CheckedFlutter @('test', '--concurrency=1')
    } finally {
        $env:PATH = $previousPath
        [Environment]::SetEnvironmentVariable('MUSIC_TIME_LIBMPV', $previousLibmpv, 'Process')
    }
    & (Join-Path $PSScriptRoot 'test-windows-integration.ps1') -Executable (Join-Path $bundle 'music_time.exe')
    if ($LASTEXITCODE -ne 0) { throw 'Falha na integração nativa.' }
    & (Join-Path $PSScriptRoot 'test-data-restart.ps1') -Executable (Join-Path $bundle 'music_time.exe')
    if ($LASTEXITCODE -ne 0) { throw 'Falha na validação de dados.' }
    & (Join-Path $PSScriptRoot 'package-windows.ps1')
} finally {
    Pop-Location
}
