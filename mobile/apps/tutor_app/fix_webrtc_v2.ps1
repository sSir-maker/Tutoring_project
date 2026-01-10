# Script amélioré pour corriger flutter_webrtc - supprime uniquement l'API obsolète Registrar
$pubCache = "$env:LOCALAPPDATA\Pub\Cache\hosted\pub.dev"
$webrtcDirs = Get-ChildItem -Path $pubCache -Filter "flutter_webrtc-*" -Directory -ErrorAction SilentlyContinue

if ($webrtcDirs) {
    foreach ($dir in $webrtcDirs) {
        $webrtcPath = Join-Path $dir.FullName "android\src\main\java\com\cloudwebrtc\webrtc\FlutterWebRTCPlugin.java"
        
        if (Test-Path $webrtcPath) {
            Write-Host "Correction de flutter_webrtc : $webrtcPath"
            
            # Lire tout le contenu
            $content = Get-Content $webrtcPath -Raw
            
            # Vérifier si le fichier est déjà cassé (se termine par un commentaire)
            if ($content -match '\*\s*Plugin registration\.\s*\*\s*$') {
                Write-Host "Fichier semble cassé, restauration necessaire..."
                # Télécharger depuis pub.dev ou restaurer depuis backup
                # Pour l'instant, on va juste supprimer le fichier et laisser flutter pub get le restaurer
                Remove-Item $webrtcPath -Force
                Write-Host "Fichier supprime. Executez 'flutter pub get' pour le restaurer."
                break
            }
            
            # Supprimer uniquement l'import Registrar (ligne complète)
            $lines = $content -split "`r?`n"
            $newLines = @()
            $inRegisterWith = $false
            $braceCount = 0
            
            foreach ($line in $lines) {
                # Ignorer la ligne d'import Registrar
                if ($line -match '^\s*import\s+io\.flutter\.plugin\.common\.PluginRegistry\.Registrar;') {
                    continue
                }
                
                # Détecter le début de la méthode registerWith
                if ($line -match 'public static void registerWith\(Registrar registrar\)') {
                    $inRegisterWith = $true
                    $braceCount = ($line -split '\{').Count - ($line -split '\}').Count
                    continue
                }
                
                # Si on est dans la méthode registerWith, compter les accolades
                if ($inRegisterWith) {
                    $braceCount += ($line -split '\{').Count - ($line -split '\}').Count
                    # Si on a fermé toutes les accolades, on sort de la méthode
                    if ($braceCount -le 0) {
                        $inRegisterWith = $false
                    }
                    continue
                }
                
                # Ajouter la ligne si on n'est pas dans registerWith
                $newLines += $line
            }
            
            $newContent = $newLines -join "`n"
            
            # Vérifier que le fichier se termine correctement
            if ($newContent -notmatch '\}\s*$') {
                Write-Host "ERREUR: Le fichier ne se termine pas correctement. Restauration necessaire."
                Remove-Item $webrtcPath -Force
                Write-Host "Fichier supprime. Executez 'flutter pub get' pour le restaurer."
            } else {
                Set-Content -Path $webrtcPath -Value $newContent -NoNewline
                Write-Host "Fichier corrige avec succes"
            }
            break
        }
    }
} else {
    Write-Host "flutter_webrtc non trouve dans le cache pub"
    Write-Host "Executez 'flutter pub get' d'abord."
}

