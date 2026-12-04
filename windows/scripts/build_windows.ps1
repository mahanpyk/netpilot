param([ValidateSet('Debug','Release')][string]$Configuration = 'Debug')
$ErrorActionPreference = 'Stop'
$root = Resolve-Path "$PSScriptRoot\..\.."

flutter pub get
flutter analyze
flutter test
flutter build windows --$($Configuration.ToLower())
ctest --test-dir (Join-Path $root 'build\windows\x64') -C $Configuration --output-on-failure
$runner = Join-Path $root "build\windows\x64\runner\$Configuration"
Write-Host "Windows artifacts are ready in $runner" -ForegroundColor Green
