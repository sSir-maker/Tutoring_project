# Script pour nettoyer le cache et restaurer flutter_webrtc
Write-Host "Nettoyage du cache de build..."
cd "E:\Flutter Project\Tutoring-project\mobile\apps\tutor_app"

# Nettoyer le cache Flutter
if (Get-Command flutter -ErrorAction SilentlyContinue) {
    flutter clean
} else {
    Write-Host "Flutter non trouve dans PATH, nettoyage manuel..."
}

# Supprimer le dossier build
if (Test-Path "build") {
    Remove-Item -Path "build" -Recurse -Force -ErrorAction SilentlyContinue
    Write-Host "Dossier build supprime"
}

# Supprimer le cache Gradle pour flutter_webrtc
$gradleCache = "$env:USERPROFILE\.gradle\caches"
if (Test-Path $gradleCache) {
    $webrtcCache = Get-ChildItem -Path $gradleCache -Recurse -Filter "*flutter_webrtc*" -ErrorAction SilentlyContinue
    foreach ($item in $webrtcCache) {
        Remove-Item -Path $item.FullName -Recurse -Force -ErrorAction SilentlyContinue
    }
    Write-Host "Cache Gradle pour flutter_webrtc nettoye"
}

# Restaurer le fichier FlutterWebRTCPlugin.java
Write-Host "`nRestauration de FlutterWebRTCPlugin.java..."
& "$PSScriptRoot\restore_webrtc.ps1"

Write-Host "`nNettoyage termine. Vous pouvez maintenant compiler avec 'flutter run'"

