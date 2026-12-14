$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$project = Join-Path $root 'proximity_card_scanner'
if (Test-Path $project) { throw 'Project folder already exists. Rename it before running setup again.' }
& flutter create --platforms=android --org com.example --project-name proximity_card_scanner $project
if ($LASTEXITCODE -ne 0) { throw 'flutter create failed' }
Copy-Item (Join-Path $root 'lib/main.dart') (Join-Path $project 'lib/main.dart') -Force
$manifest = Join-Path $project 'android/app/src/main/AndroidManifest.xml'
$xml = [System.IO.File]::ReadAllText($manifest)
$xml = $xml.Replace('<application', '<uses-permission android:name="android.permission.NFC" />' + "`n    " + '<uses-feature android:name="android.hardware.nfc" android:required="false" />' + "`n    " + '<application')
$xml = $xml.Replace('android:label="proximity_card_scanner"', 'android:label="Proximity Card Scanner"')
[System.IO.File]::WriteAllText($manifest, $xml, (New-Object System.Text.UTF8Encoding($false)))
$test = Join-Path $project 'test/widget_test.dart'
if (Test-Path $test) { Remove-Item $test }
Push-Location $project
try {
    & flutter pub add 'nfc_manager:4.4.0'
    if ($LASTEXITCODE -ne 0) { throw 'Dependency installation failed' }
    & flutter analyze
    if ($LASTEXITCODE -ne 0) { Write-Warning 'Analyze reported issues. Review the output before building.' }
} finally { Pop-Location }
Write-Host "Project created at $project"
Write-Host 'Open that folder and run flutter run or flutter build apk --release.'
