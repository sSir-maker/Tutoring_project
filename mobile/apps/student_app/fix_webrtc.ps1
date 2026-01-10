# Script pour corriger flutter_webrtc - supprime l'API obsolète Registrar
$pubCache = "$env:LOCALAPPDATA\Pub\Cache\hosted\pub.dev"
$webrtcDirs = Get-ChildItem -Path $pubCache -Filter "flutter_webrtc-*" -Directory -ErrorAction SilentlyContinue

if ($webrtcDirs) {
    foreach ($dir in $webrtcDirs) {
        $webrtcPath = Join-Path $dir.FullName "android\src\main\java\com\cloudwebrtc\webrtc\FlutterWebRTCPlugin.java"
        
        if (Test-Path $webrtcPath) {
            $content = Get-Content $webrtcPath -Raw -ErrorAction SilentlyContinue
            
            if ($content -match "PluginRegistry\.Registrar") {
                Write-Host "Correction de flutter_webrtc : $webrtcPath"
                
                # Supprimer l'import obsolète
                $content = $content -replace "import io\.flutter\.plugin\.common\.PluginRegistry\.Registrar;", ""
                
                # Supprimer la méthode registerWith obsolète complète
                $lines = $content -split "`r?`n"
                $newLines = @()
                $skip = $false
                $braceCount = 0
                
                foreach ($line in $lines) {
                    if ($line -match "public static void registerWith\(Registrar registrar\)") {
                        $skip = $true
                        $braceCount = ($line -split '\{').Count - ($line -split '\}').Count
                    }
                    
                    if ($skip) {
                        $braceCount += ($line -split '\{').Count - ($line -split '\}').Count
                        if ($braceCount -le 0) {
                            $skip = $false
                        }
                    } else {
                        $newLines += $line
                    }
                }
                
                $content = $newLines -join "`n"
                
                Set-Content -Path $webrtcPath -Value $content -NoNewline
                Write-Host "Fichier corrige avec succes"
            } else {
                Write-Host "Fichier deja corrige ou ne contient pas l'API obsolete"
            }
            break
        }
    }
} else {
    Write-Host "flutter_webrtc non trouve dans le cache pub"
    Write-Host "Executez 'flutter pub get' d'abord."
}

