# Use the project's pinned SDK without changing the user's global Flutter/PATH.
$ErrorActionPreference = 'Stop'
$projectRoot = Split-Path -Parent $PSScriptRoot
$pinnedVersion = (Get-Content -LiteralPath (Join-Path $projectRoot '.fvmrc') -Raw | ConvertFrom-Json).flutter
$sdkCandidates = @(
  $env:PNEUMA_FLUTTER_SDK
  (Join-Path $projectRoot '.fvm/flutter_sdk')
  "C:\Coding\flutter-sdks\$pinnedVersion\flutter"
)
$sdkRoot = $sdkCandidates | Where-Object {
  $_ -and (Test-Path -LiteralPath (Join-Path $_ 'bin/flutter.bat'))
} | Select-Object -First 1
if (-not $sdkRoot) {
  throw "Flutter $pinnedVersion is required. Install it with FVM or set PNEUMA_FLUTTER_SDK to its SDK folder."
}

$flutterCommand = Join-Path $sdkRoot 'bin/flutter.bat'
$versionFile = Join-Path $sdkRoot 'bin/cache/flutter.version.json'
if (-not (Test-Path -LiteralPath $versionFile)) {
  & $flutterCommand --version
  if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}
$sdkVersion = Get-Content -LiteralPath $versionFile -Raw | ConvertFrom-Json
if ($sdkVersion.flutterVersion -ne $pinnedVersion -or $sdkVersion.channel -ne 'stable') {
  throw "This project requires Flutter $pinnedVersion stable; selected SDK is $($sdkVersion.flutterVersion) $($sdkVersion.channel)."
}

Push-Location $projectRoot
try {
  & $flutterCommand @args
  exit $LASTEXITCODE
} finally {
  Pop-Location
}
