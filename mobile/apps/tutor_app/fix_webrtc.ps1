# Script pour corriger flutter_webrtc - supprime l'API obsolète Registrar
$pubCache = "$env:LOCALAPPDATA\Pub\Cache\hosted\pub.dev"
$webrtcDirs = Get-ChildItem -Path $pubCache -Filter "flutter_webrtc-*" -Directory -ErrorAction SilentlyContinue

if ($webrtcDirs) {
    foreach ($dir in $webrtcDirs) {
        $webrtcPath = Join-Path $dir.FullName "android\src\main\java\com\cloudwebrtc\webrtc\FlutterWebRTCPlugin.java"
        $dirPath = Split-Path $webrtcPath -Parent
        
        # Si le fichier n'existe pas, le restaurer
        if (-not (Test-Path $webrtcPath)) {
            Write-Host "Fichier manquant detecte. Restauration..."
            if (-not (Test-Path $dirPath)) {
                New-Item -ItemType Directory -Path $dirPath -Force | Out-Null
            }
            # Appeler le script de restauration
            $restoreScript = Join-Path $PSScriptRoot "restore_webrtc.ps1"
            if (Test-Path $restoreScript) {
                & $restoreScript
            } else {
                Write-Host "ERREUR: Script de restauration non trouve: $restoreScript"
                Write-Host "Executez 'flutter pub get' pour restaurer le package."
                exit 1
            }
        }
        
        if (Test-Path $webrtcPath) {
            $content = Get-Content $webrtcPath -Raw -ErrorAction SilentlyContinue
            
            # Vérifier si le fichier est cassé (se termine par un commentaire sans code après)
            if ($content -match '\*\s*Plugin registration\.\s*\*\s*$' -or $content.Length -lt 1000) {
                Write-Host "ERREUR: Fichier semble casse. Suppression pour restauration..."
                Remove-Item $webrtcPath -Force
                Write-Host "Fichier supprime. Executez 'flutter pub get' puis relancez ce script."
                break
            }
            
            if ($content -match "PluginRegistry\.Registrar") {
                Write-Host "Correction de flutter_webrtc : $webrtcPath"
                
                # Supprimer uniquement l'import Registrar (ligne complète avec saut de ligne)
                $content = $content -replace "(?m)^\s*import\s+io\.flutter\.plugin\.common\.PluginRegistry\.Registrar;\s*\r?\n", ""
                
                # Supprimer la méthode registerWith obsolète complète
                $lines = $content -split "`r?`n"
                $newLines = @()
                $skip = $false
                $braceCount = 0
                
                foreach ($line in $lines) {
                    # Détecter le début de la méthode registerWith
                    if ($line -match "public static void registerWith\(Registrar registrar\)") {
                        $skip = $true
                        $braceCount = ($line -split '\{').Count - ($line -split '\}').Count
                        # Ne pas ajouter cette ligne
                        continue
                    }
                    
                    # Si on est dans la méthode registerWith, compter les accolades
                    if ($skip) {
                        $braceCount += ($line -split '\{').Count - ($line -split '\}').Count
                        # Si on a fermé toutes les accolades, on sort de la méthode
                        if ($braceCount -le 0) {
                            $skip = $false
                        }
                        # Ne pas ajouter les lignes de la méthode
                        continue
                    }
                    
                    # Ajouter la ligne si on n'est pas dans registerWith
                    $newLines += $line
                }
                
                $newContent = $newLines -join "`n"
                
                # Vérifier que le fichier se termine correctement (doit se terminer par })
                if ($newContent -notmatch '\}\s*$') {
                    Write-Host "ERREUR: Le fichier ne se termine pas correctement apres modification."
                    Write-Host "Restauration du fichier original..."
                    Remove-Item $webrtcPath -Force
                    Write-Host "Fichier supprime. Executez 'flutter pub get' puis relancez ce script."
                } else {
                    Set-Content -Path $webrtcPath -Value $newContent -NoNewline
                    Write-Host "Fichier corrige avec succes"
                }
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
