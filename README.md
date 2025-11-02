# Tutorat — Backend & Apps (README)

> Monorepo minimal pour un service d’aide/tutorat avec **FastAPI + SQLAlchemy + Stripe + FCM** côté backend, et **Flutter** (student_app & tutor_app) côté mobile.  
> Ce document couvre : **schéma de données**, **API**, **temps‑réel (WebSocket + WebRTC)**, **paiements Stripe (manual capture)**, **notifications FCM**, **upload d’images**, **setup local**, et **troubleshooting**.

---

## ✨ Vue d’ensemble

- **Backend** : FastAPI, SQLAlchemy, JWT (Bearer), Stripe PaymentIntents (capture manuelle), FCM (notifications), WebSocket pour chat/signaling WebRTC, upload d’images (multipart).
- **Mobile** : Flutter apps `student_app` et `tutor_app`. Découverte tuteurs, messagerie instantanée, WebRTC (flutter_webrtc), intégration Stripe (flutter_stripe), FCM.

---

## 🧱 Modèle de données (SQLAlchemy)

### Entités principales

#### `users`
| Colonne | Type | Notes |
|---|---|---|
| `id` | int PK | |
| `email` | str, unique, not null | |
| `hashed_password` | str, nullable | null si compte Google |
| `google_id` | str, unique, nullable | login Google |
| `is_tutor` | bool | rôle |
| `first_name`, `last_name` | str | facultatif |
| `latitude`, `longitude` | float, nullable | dernière position |
| `service_radius_km` | float, nullable | rayon max pour in_person |
| `is_on_duty` | bool default false | dispo « en service » |
| `next_exam_subject` | str, nullable | côté étudiant |
| `next_exam_date` | date, nullable | côté étudiant |
| `hourly_rate_cents` | int, nullable | (optionnel) |
| `bio` | str, nullable | (optionnel) |

Relations :  
- `subjects` (M2M via `user_subjects`)  
- `availabilities` (1‑N)  
- `reviews` (via `bookings`)  

Index/Contraintes : `unique(email)`, `unique(google_id)`

---

#### `subjects`
| Colonne | Type | Notes |
|---|---|---|
| `id` | int PK | |
| `name` | str unique | |
| `difficulty` | int (1..5), default 1 | |
| `demand_window_minutes` | int, default 60 | fenêtre glissante pour la demande |

---

#### `user_subjects` (table de liaison)
| Colonne | Type | Notes |
|---|---|---|
| `user_id` | int FK → users.id | tutor |
| `subject_id` | int FK → subjects.id | |

PK composite `(user_id, subject_id)`.

---

#### `availabilities`
| Colonne | Type | Notes |
|---|---|---|
| `id` | int PK | |
| `tutor_id` | int FK → users.id | |
| `day_of_week` | int (0=Mon..6=Sun) | |
| `start_time` | time | |
| `end_time` | time | |
| `is_online` | bool | |
| `is_in_person` | bool | |

---

#### `help_requests`
| Colonne | Type | Notes |
|---|---|---|
| `id` | int PK | |
| `student_id` | int FK → users.id | |
| `subject_id` | int FK → subjects.id | |
| `description` | str, nullable | |
| `objective` | str | « Aide express », « Entraide », etc. |
| `duration_min` | int | 15..240 |
| `budget_cents` | int, nullable | |
| `mode` | enum/str | `online` \| `in_person` \| `hybrid` |
| `latitude`, `longitude` | float, nullable | |
| `created_at` | datetime | default now |

Index : `(subject_id, created_at desc)`

---

#### `bookings`
| Colonne | Type | Notes |
|---|---|---|
| `id` | int PK | |
| `student_id` | int FK → users.id | |
| `tutor_id` | int FK → users.id | |
| `availability_id` | int FK → availabilities.id | |
| `scheduled_for` | datetime | |
| `status` | str | `pending` \| `confirmed` \| `cancelled` \| `completed` |
| `quoted_price_cents` | int | devis appliqué |
| `booked_hourly_cents` | int | tarif horaire retenu |
| `final_price_cents` | int, nullable | à la clôture |
| `platform_fee_cents` | int, nullable | ~20% |
| `tutor_payout_cents` | int, nullable | |
| `currency` | str default `cad` | optionnel |
| `payment_intent_id` | str, nullable | Stripe PI |
| `paid_at` | datetime, nullable | |
| `surge_multiplier` | float, nullable | optionnel |
| `mode_surcharge_pct` | float, nullable | optionnel |
| `subject_id` | int, nullable | rappel sujet |

Index : `(tutor_id, scheduled_for)`, `(student_id, scheduled_for)`

---

#### `reviews`
| Colonne | Type | Notes |
|---|---|---|
| `id` | int PK | |
| `booking_id` | int FK → bookings.id | unique |
| `student_id` | int FK → users.id | |
| `tutor_id` | int FK → users.id | |
| `rating` | int (1..5) | |
| `comment` | str | |

---

#### `device_tokens`
| Colonne | Type | Notes |
|---|---|---|
| `id` | int PK | |
| `user_id` | int FK → users.id | |
| `token` | str unique | |
| `platform` | str, nullable | `ios` \| `android` |

---

### Diagramme (Mermaid)

```mermaid
erDiagram
  USERS ||--o{ USER_SUBJECTS : teaches
  SUBJECTS ||--o{ USER_SUBJECTS : taught_in

  USERS ||--o{ AVAILABILITIES : has
  USERS ||--o{ HELP_REQUESTS : creates
  SUBJECTS ||--o{ HELP_REQUESTS : requested_for

  USERS ||--o{ BOOKINGS : student
  USERS ||--o{ BOOKINGS : tutor
  AVAILABILITIES ||--o{ BOOKINGS : reserves
  SUBJECTS ||--o{ BOOKINGS : about

  BOOKINGS ||--|| REVIEWS : feedback_for

  USERS ||--o{ DEVICE_TOKENS : owns
```

---

## 🔐 AuthN/AuthZ

- **Login** : `POST /login` (form‑urlencoded: `username`, `password`) → JWT (Bearer).
- **Google login** : `POST /google-login` (id token) → création/connexion.
- **Protection** : endpoints sensibles via `Depends(auth.get_current_user)`.
- **WebSocket** : auth par **query param `?token=JWT`** (vérifié dans `realtime.py`).

> **Tip 403 WebSocket** : toujours ouvrir `ws(s)://host/ws/instant-help/{id}?token=...` (pas de header).

---

## 💳 Paiements (Stripe, manual capture)

- **Créer un PI** : `POST /payments/create-intent` → `client_secret`, `payment_intent_id`  
  Utilisé côté mobile avec **PaymentSheet** pour **autoriser** (pas capturer).  
- **Webhook** `/payments/webhook` : traite `payment_intent.succeeded`/`failed` (dev/prod selon config).  
- **Remboursement** : `POST /payments/refund` (par `booking_id`) — simple.

> Flux “instantané” : `instant-start` crée PI (confirmation côté élève), `instant-complete` calcule la durée réelle et **capture** (ou aj. partielle).

---

## 📡 Temps réel (chat + signaling WebRTC)

### Endpoint WS
```
GET /ws/instant-help/{help_request_id}?token={JWT}
```
**Types de messages JSON** émis/reçus (extrait) :
```json
{ "type": "join", "role": "student|tutor", "user_id": 123 }
{ "type": "chat_text", "text": "Bonjour" }
{ "type": "chat_image", "url": "https://.../uploads/abc.jpg" }
{ "type": "webrtc_offer", "sdp": "..." }
{ "type": "webrtc_answer", "sdp": "..." }
{ "type": "webrtc_ice", "candidate": { "candidate": "...", "sdpMid": "...", "sdpMlineIndex": 0 } }
{ "type": "tutor_joined", "tutor_id": 42 }
{ "type": "start" }   // démarrer timer côté clients
{ "type": "end" }     // termine
```

### Signaling (flutter_webrtc)
- Création `RTCPeerConnection` avec STUN `stun:stun.l.google.com:19302`.
- Échanges SDP offer/answer et ICE via WS.
- Re‑négociation simple côté client si `IceConnectionStateDisconnected`/`PeerConnectionStateFailed` (2 tentatives).

---

## 🔔 Notifications (FCM)

- **Backend** (`fcm.py`) envoie via **HTTP v1** (OAuth service account).  
  Scopes : `https://www.googleapis.com/auth/firebase.messaging`
- **Types envoyés** :  
  - `new_help_request` → payload `{ type, help_request_id }` (ciblé tokens des tuteurs compatibles/proches)  
  - `tutor_joined` (optionnel) → payload `{ type, help_request_id }`
- **Mobile** : service centralisé `tutorat_core/lib/services/fcm_service.dart`
  - `FcmService.init()` : initialise Firebase, permissions iOS, handlers onMessage/onMessageOpenedApp, background handler.
  - Callbacks exposés : `onNewHelpRequest`, `onTutorJoined` (branchés dans chaque app).

---

## 🗂 Endpoints REST (extraits)

### Auth & profil
- `POST /register/student`
- `POST /register/tutor`
- `POST /login` → `{ access_token, token_type }`
- `POST /google-login`
- `GET /me`
- `PUT /me/profile` `{ first_name?, last_name? }`
- `PUT /me/location` `{ latitude, longitude }`
- `PUT /me/next-exam` `{ subject, date }`

### Matières & dispos
- `POST /subjects/` `{ name, difficulty?, demand_window_minutes? }`
- `GET /subjects/`
- `POST /tutors/{tutor_id}/subjects` `{ subject_ids: [...] }`
- `GET /tutors/{tutor_id}/availabilities/`
- `POST /tutors/{tutor_id}/availabilities/`
- `PUT /tutors/me/weekly-availability` `{ days: [...] }`
- `PUT /tutors/me/settings` `{ service_radius_km? }`
- `PUT /tutors/me/status` `{ is_on_duty }`
- `GET /tutors/{tutor_id}/profile`

### Help requests & matching
- `POST /help-requests/` `{ subject_id, objective, duration_min, mode, [lat,lon], [desc], [budget_cents] }`
- `GET /help-requests/?subject_id=`
- `GET /tutors/advanced-search` (géoloc + créneau + mode)
- `GET /tutors/me/matches` (tri distance/date + pagination)

### Bookings
- `POST /bookings/` (étudiant) → crée, price estimate & quote appliqué
- `GET /bookings/me`
- `PATCH /bookings/{id}` `{ action: "confirm"|"cancel"|"complete", actual_duration_min? }`

### Pricing
- `GET /pricing/estimate` (renvoie un format **normalisé** : `hourly_cents`, `estimated_total_cents`, `surge_multiplier`, etc.)

### Payments
- `POST /payments/create-intent` → `client_secret` (PaymentSheet)
- `POST /payments/refund`
- `POST /payments/webhook` (Stripe)

### Uploads
- `POST /upload/chat-image` (multipart `file`) → `{ url }` (stockage local `uploads/` ou S3/Cloud Storage)

---

## 🧮 Pricing (surge simplifié)

`crud.estimate_price_cents(...)` :  
- Base horaire par difficulté (25$..45$ CAD/h) × durée (min 0.5h)  
- Multiplicateur **mode** : online=1.0, in_person=1.10, hybrid=1.05  
- **Surge** : `1 + α * ( (demand+1)/(supply+1) - 1 )` (α∈[0..1])  
- Retour **brut** + `parts{ base_per_hour_cents, duration_hours, mode_mult, surge_mult, scarcity_index, supply, demand }`  
- Les endpoints **normalisent** systématiquement vers le schéma public (`hourly_cents`, `estimated_total_cents`, etc.).

---

## ⚙️ Setup backend (dev)

```bash
python -m venv venv
source venv/bin/activate
pip install -r requirements.txt

# Variables d’environnement (.env)
cp .env.example .env
# Édite STRIPE_SECRET_KEY, STRIPE_WEBHOOK_SECRET, JWT_SECRET, JWT_ALG, FIREBASE_PROJECT_ID,
# GOOGLE_APPLICATION_CREDENTIALS (chemin absolu vers le JSON compte de service).

# DB (si Alembic): alembic upgrade head
# sinon: décommente Base.metadata.create_all(bind=engine) dans main.py au premier run

uvicorn main:app --reload --host 0.0.0.0 --port 8000
```

### `.env` (exemple)
```
JWT_SECRET=change_me
JWT_ALG=HS256

STRIPE_SECRET_KEY=sk_test_xxx
STRIPE_WEBHOOK_SECRET=whsec_xxx

FIREBASE_PROJECT_ID=ton-projet-firebase
GOOGLE_APPLICATION_CREDENTIALS=/abs/path/to/service-account.json

# Upload local
UPLOAD_DIR=./uploads
PUBLIC_BASE_URL=http://localhost:8000
```

---

## 📱 Setup mobile (Flutter)

### Points importants
- **Base URL** (`tutorat_core/utils/constants.dart`)
  - Android émulateur → `http://10.0.2.2:8000`
  - iOS simulateur → `http://127.0.0.1:8000`
- **WebSocket** : convertir http→ws (`ws://.../ws/instant-help/{id}?token=JWT`)
- **iOS** : activer **Local Network** & **App Transport Security** si nécessaire (Info.plist).

### student_app
- `StudentRoot` (navbar) : Accueil, Ressources, Recherche, Carrières, Compte.
- Feuilles **Intentions rapides** → `createHelpRequest` → **InstantSessionDialog** (chat/RTC) + **PaymentSheet**.

### tutor_app
- `TutorInstantJoinScreen` : auto‑sélection de la meilleure demande (proche/compétente) via `GET /tutors/me/matches`.
- Ouvre **InstantSessionDialog** côté tuteur.  
- FCM : abonné à `FcmService.onNewHelpRequest` pour ouvrir automatiquement l’écran.

---

## 🧪 Routes de test utiles

```bash
# Auth
curl -X POST -d "username=a@a.com&password=secret" http://127.0.0.1:8000/login

# Subjects
curl http://127.0.0.1:8000/subjects/

# Tutor matches (Bearer)
curl -H "Authorization: Bearer <JWT>" "http://127.0.0.1:8000/tutors/me/matches?max_distance_km=20"

# WS debug (remplace <JWT> et <ID>), via websocat par ex.
websocat "ws://127.0.0.1:8000/ws/instant-help/<ID>?token=<JWT>"
```

---

## 🧰 Troubleshooting

- **401 “Could not validate credentials”** : vérifier enchaînement *login → stocker JWT → requêtes avec header* ; côté WS, utiliser `?token=` (pas d’Authorization header).
- **403 WebSocket** : URL de WS incorrecte (path, schéma, **query param token** manquant). Sur iOS, autoriser **Local Network**.
- **PaymentSheet échoue** : vérifier `STRIPE_SECRET_KEY` + PI en **manual capture** ; oublier les clés de test en prod.
- **Images non visibles** : endpoint `POST /upload/chat-image` doit renvoyer une URL *publique* (ex. `PUBLIC_BASE_URL + /static/uploads/...`). Servir le dossier via `app.mount("/static", StaticFiles(...))`.
- **FCM silencieux** : vérifier `FIREBASE_PROJECT_ID` & chemin JSON compte de service, droits messagerie activés, token device bien enregistré (`/me/devices`). iOS : autorisations notif + foreground presentation options.

---

## 📦 Structure (indicative)

```
backend/
  ├─ main.py
  ├─ realtime.py
  ├─ payments.py
  ├─ fcm.py
  ├─ models.py, schemas.py, crud.py, database.py, settings.py
  ├─ uploads/  (si stockage local)
  └─ requirements.txt

tutorat_core/
  ├─ lib/
  │   ├─ tutorat_core.dart
  │   ├─ services/
  │   │   ├─ api_service.dart
  │   │   └─ fcm_service.dart
  │   └─ utils/constants.dart
  └─ pubspec.yaml

student_app/
  └─ lib/ (screens, widgets, ...)

tutor_app/
  └─ lib/ (screens, widgets, ...)
```

---

## ✅ Contribuer

1. Créer une branche `feat/...`  
2. Commit conventionnel : `feat: ...`, `fix: ...`, `docs: ...`  
3. PR avec description fonctionnelle + checklist de test

---

## 📝 Licence

MIT (à venir)

---

### Notes
- Ce README reflète les endpoints et modèles présents dans les fichiers `main.py`, `crud.py`, `payments.py`, `realtime.py`, `fcm.py` tels que fournis.  
- Ajout a venir de toute table/endpoint additionnel (p. ex. `messages`, `instant_matches`) ici si vous les introduisez.
