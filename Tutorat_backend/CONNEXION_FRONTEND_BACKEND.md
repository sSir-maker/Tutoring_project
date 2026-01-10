# Connexion Frontend-Backend

Ce document décrit les modifications apportées pour connecter le frontend (Tutorat_frontend) au backend (Tutorat_backend).

## Modifications apportées

### 1. API Gateway - Routing amélioré

Le fichier `api-gateway/app/services/routing.py` a été mis à jour pour mapper les endpoints du frontend vers les services backend appropriés.

#### Mappings principaux :

- **Auth** :
  - `/login` → `auth-service/auth/login`
  - `/register/student` → `auth-service/auth/register/student`
  - `/register/tutor` → `auth-service/auth/register/tutor`

- **Subjects** :
  - `/subjects/` → `subject-service/subject/`

- **User** :
  - `/me` → `user-service/users/{user_id}` (extrait du JWT)
  - `/me/profile` → `user-service/users/{user_id}/profile`
  - `/me/location` → `user-service/users/{user_id}/location`

- **Bookings** :
  - `/bookings/me` → `booking-service/booking/instant-bookings?student_id={user_id}`

- **Help Requests** :
  - `/help-requests/` → `matching-service/matching/help-requests`

- **Tutors** :
  - `/tutors/...` → `user-service/users/...` (pour l'instant)

### 2. Support CORS

Le support CORS a été ajouté à l'API Gateway pour permettre les requêtes du frontend :
- Package `flask-cors` ajouté
- CORS activé dans `api-gateway/app/__init__.py`

### 3. Gestion JWT

L'API Gateway peut maintenant extraire l'ID de l'utilisateur du token JWT pour les endpoints `/me` :
- Package `PyJWT` ajouté
- Fonction `_get_user_id_from_token()` pour décoder le JWT

### 4. Conversion form-data vers JSON

Le routing gère maintenant la conversion de `application/x-www-form-urlencoded` vers JSON pour les endpoints qui nécessitent du JSON (comme `/login`).

### 5. Endpoints d'inscription

Les endpoints `/register/student` et `/register/tutor` ont été ajoutés au service auth (`auth-service/app/routes.py`).

## Démarrage de l'application

### 1. Démarrer le backend

```bash
cd Tutorat_backend
docker-compose up --build
```

Cela démarre :
- L'API Gateway sur le port 8000
- Tous les services backend (auth, user, booking, matching, subject, etc.)
- Les bases de données PostgreSQL

### 2. Démarrer le frontend

```bash
cd Tutorat_frontend/tutorat_frontend
flutter run
```

### 3. Configuration du frontend

Le frontend est configuré pour se connecter à :
- **Android Emulator** : `http://10.0.2.2:8000`
- **iOS Simulator** : `http://127.0.0.1:8000`
- **Appareil physique** : Modifier l'IP dans `lib/utils/constants.dart` ou `lib/core/api.dart`

## Endpoints disponibles

### Auth
- `POST /login` - Connexion
- `POST /register/student` - Inscription étudiant
- `POST /register/tutor` - Inscription tuteur

### User
- `GET /me` - Obtenir le profil de l'utilisateur actuel
- `PUT /me/profile` - Mettre à jour le profil
- `PUT /me/location` - Mettre à jour la localisation

### Subjects
- `GET /subjects/` - Liste des matières
- `POST /subjects/` - Créer une matière

### Bookings
- `GET /bookings/me` - Obtenir les réservations de l'utilisateur actuel
- `POST /bookings/` - Créer une réservation

### Help Requests
- `GET /help-requests/` - Liste des demandes d'aide
- `POST /help-requests/` - Créer une demande d'aide

## Notes importantes

1. **JWT Secret** : Pour la production, il faudra configurer le même secret JWT dans l'API Gateway et le service auth.

2. **Endpoints manquants** : Certains endpoints utilisés par le frontend ne sont pas encore implémentés dans les services backend. Ils devront être ajoutés au fur et à mesure :
   - `/tutors/{id}/profile`
   - `/tutors/{id}/subjects`
   - `/tutors/{id}/availabilities`
   - `/tutors/advanced-search`
   - `/tutors/me/matches`
   - `/pricing/estimate`
   - `/payments/create-intent`
   - etc.

3. **Base de données** : Les services utilisent des bases de données PostgreSQL séparées. Assurez-vous que les migrations sont exécutées.

4. **CORS** : CORS est activé pour toutes les origines en développement. Pour la production, il faudra restreindre les origines autorisées.

## Dépannage

### Erreur 404 "Service not found"
- Vérifiez que le chemin de l'endpoint est correct
- Vérifiez que le service backend correspondant est démarré

### Erreur 401 "Authentication required"
- Vérifiez que le token JWT est présent dans le header `Authorization: Bearer <token>`
- Vérifiez que le token est valide

### Erreur 503 "Service unavailable"
- Vérifiez que le service backend correspondant est démarré et accessible
- Vérifiez les logs Docker pour voir les erreurs

### Erreur CORS
- Vérifiez que `flask-cors` est installé dans l'API Gateway
- Vérifiez que CORS est activé dans `api-gateway/app/__init__.py`

