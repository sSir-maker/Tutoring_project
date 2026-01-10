# Instructions de Build

## Problème connu : flutter_webrtc

Le package `flutter_webrtc` version 0.9.48 utilise une API obsolète (`PluginRegistry.Registrar`) qui n'existe plus dans les versions récentes de Flutter.

## Solution

**IMPORTANT** : Exécutez ces commandes dans l'ordre :

1. **Appliquez le correctif** (le script restaure automatiquement le fichier s'il est manquant) :
   ```powershell
   cd "E:\Flutter Project\Tutoring-project\mobile\apps\tutor_app"
   powershell -ExecutionPolicy Bypass -File fix_webrtc.ps1
   ```

   Si le fichier est complètement manquant, utilisez le script de restauration :
   ```powershell
   powershell -ExecutionPolicy Bypass -File restore_webrtc.ps1
   ```

2. **Compilez votre application** :
   ```powershell
   flutter run
   ```

## Note

- Ce script supprime automatiquement l'import et la méthode `registerWith` obsolètes du fichier Java de `flutter_webrtc` dans le cache pub.
- **Exécutez le script après chaque `flutter pub get`** car le cache pub peut être régénéré.
- Si le script détecte que le fichier est cassé, il le supprimera automatiquement pour permettre à `flutter pub get` de le restaurer.

## Problèmes de cache Kotlin

Si vous rencontrez des erreurs de cache Kotlin (Storage already registered), nettoyez le cache de build :

```powershell
flutter clean
Remove-Item -Path "build" -Recurse -Force -ErrorAction SilentlyContinue
flutter pub get
powershell -ExecutionPolicy Bypass -File fix_webrtc.ps1
```
