# Build a Windows release and package it in dist\:
#   Solacium-X.Y.Z-windows-x64-setup.exe   installer (needs Inno Setup 6.3 or newer)
#   Solacium-X.Y.Z-windows-x64.zip         portable copy
#
# Like flutter-build.sh, the built-in TMDB key comes from $env:YOURFLIX_TMDB_KEY
# or a .tmdb-key file in the project root.
$ErrorActionPreference = 'Stop'
Set-Location (Join-Path $PSScriptRoot '..')

$match = Select-String -Path pubspec.yaml -Pattern '^version:\s*([0-9.]+)'
$version = $match.Matches[0].Groups[1].Value

$key = $env:YOURFLIX_TMDB_KEY
if (-not $key -and (Test-Path .tmdb-key)) { $key = (Get-Content .tmdb-key -Raw).Trim() }
$defines = @("--dart-define=APP_VERSION=$version")
if ($key) {
    $defines += "--dart-define=TMDB_KEY=$key"
    Write-Host 'Building with the built-in TMDB key.'
} else {
    Write-Warning 'No built-in TMDB key. Users will need their own.'
}

flutter build windows --release @defines
if ($LASTEXITCODE) { throw 'flutter build failed' }

$release = 'build\windows\x64\runner\Release'

# The Visual C++ runtime, which not every PC has.
foreach ($dll in 'msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll') {
    Copy-Item (Join-Path $env:SystemRoot "System32\$dll") $release
}
Copy-Item LICENSE (Join-Path $release 'LICENSE.txt')

New-Item -ItemType Directory -Force dist | Out-Null
Compress-Archive -Path "$release\*" -DestinationPath "dist\Solacium-$version-windows-x64.zip" -Force

$iscc = (Get-Command iscc -ErrorAction SilentlyContinue).Source
if (-not $iscc) { $iscc = Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6\ISCC.exe' }
if (-not (Test-Path $iscc)) { throw 'Inno Setup was not found. Get it from https://jrsoftware.org/isdl.php' }
& $iscc "/DAppVersion=$version" windows\installer\yourflix.iss
if ($LASTEXITCODE) { throw 'Inno Setup failed' }
