from __future__ import annotations

import os
from math import ceil
from typing import List, Optional

from fastapi.staticfiles import StaticFiles
import stripe
from dotenv import load_dotenv
from fastapi import Body, Depends, FastAPI, File, HTTPException, Query, UploadFile, status
from fastapi.security import OAuth2PasswordRequestForm
from pydantic import BaseModel
from sqlalchemy.orm import Session

import auth
import models, schemas, crud
from auth import create_access_token
from database import SessionLocal, engine
from models import Base
from datetime import datetime, time as dtime
from realtime import router as realtime_router
from tutors import router as tutors_router
from instant import instant_router


load_dotenv()

from fcm import send_to_tokens
import payments

# Si tu utilises Alembic, laisse la ligne ci-dessous commentée.
# Base.metadata.create_all(bind=engine)

app = FastAPI()

app.include_router(payments.router)
app.include_router(realtime_router)
app.include_router(tutors_router)
app.include_router(instant_router)

# Static pour servir les uploads (images chat)
os.makedirs("static/uploads", exist_ok=True)
app.mount("/static", StaticFiles(directory="static"), name="static")

# --- DB session par requête ---
def get_db():
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()


def notify_new_request(tutor_device_tokens: list[str], subject: str):
    title = "Nouvelle demande d’aide"
    body = f"Demande en {subject}"
    send_to_tokens(tutor_device_tokens, title, body, data={"type":"new_help_request"})


# ------------- UPLOAD (images chat) -------------
@app.post("/upload")
async def upload_file(file: UploadFile = File(...)):
    """
    Upload d'image (multipart). Stockée sous static/uploads/.
    Retourne une URL publique.
    """
    ext = os.path.splitext(file.filename or "")[-1].lower()
    if ext not in (".png", ".jpg", ".jpeg", ".webp", ".gif"):
        raise HTTPException(status_code=400, detail="Format non supporté")

    ts = datetime.utcnow().strftime("%Y%m%d%H%M%S%f")
    fname = f"{ts}{ext}"
    path = os.path.join("static", "uploads", fname)

    data = await file.read()
    with open(path, "wb") as f:
        f.write(data)

    public_base = os.getenv("PUBLIC_BASE_URL", "http://127.0.0.1:8000").rstrip("/")
    url = f"{public_base}/static/uploads/{fname}"
    return {"url": url}


# --- Profil utilisateur minimal ---
class ProfileUpdate(BaseModel):
    first_name: Optional[str] = None
    last_name: Optional[str] = None


@app.put("/me/profile", response_model=schemas.UserOut)
def update_profile(
    p: ProfileUpdate,
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db),
):
    if p.first_name is not None:
        current_user.first_name = p.first_name
    if p.last_name is not None:
        current_user.last_name = p.last_name
    db.commit()
    db.refresh(current_user)
    return current_user


# --- Inscriptions (séparées étudiant / tuteur) ---
@app.post("/register/student", response_model=schemas.UserOut, status_code=201)
def register_student(body: schemas.StudentRegister, db: Session = Depends(get_db)):
    if crud.get_user_by_email(db, body.email):
        raise HTTPException(status_code=400, detail="Email déjà utilisé")
    uc = schemas.UserCreate(
        email=body.email,
        password=body.password,
        is_tutor=False,
        first_name=body.first_name,
        last_name=body.last_name,
    )
    user = crud.create_user(db, uc)
    return user


@app.post("/register/tutor", response_model=schemas.UserOut, status_code=201)
def register_tutor(body: schemas.TutorRegister, db: Session = Depends(get_db)):
    if crud.get_user_by_email(db, body.email):
        raise HTTPException(status_code=400, detail="Email déjà utilisé")
    if not body.subjects:
        raise HTTPException(
            status_code=422, detail="La liste des matières est obligatoire pour un tuteur."
        )
    uc = schemas.UserCreate(
        email=body.email,
        password=body.password,
        is_tutor=True,
        subjects=body.subjects,
        first_name=body.first_name,
        last_name=body.last_name,
    )
    user = crud.create_user(db, uc)
    return user


# --- Auth ---
@app.post("/login", response_model=schemas.Token)
def login(
    form_data: OAuth2PasswordRequestForm = Depends(),
    db: Session = Depends(get_db),
):
    user = crud.authenticate_user(db, form_data.username, form_data.password)
    if not user:
        raise HTTPException(status_code=401, detail="Email ou mot de passe invalide")

    # ✅ sub = str(user.id)
    access_token = auth.create_access_token(data={"sub": str(user.id)})
    return {"access_token": access_token, "token_type": "bearer"}


@app.post("/google-login", response_model=schemas.Token)
def google_login(token: str = Body(..., embed=True), db: Session = Depends(get_db)):
    idinfo = auth.verify_google_token(token)
    if not idinfo:
        raise HTTPException(status_code=401, detail="Token Google invalide")

    email = idinfo.get("email")
    google_id = idinfo.get("sub")

    user = crud.get_user_by_google_id(db, google_id)
    if not user:
        from schemas import UserCreate
        user_in = UserCreate(
            email=email,
            password=None,
            google_id=google_id,
            is_tutor=False,
        )
        user = crud.create_user(db, user_in)

    # ✅ sub = str(user.id) (et non user.google_id)
    access_token = auth.create_access_token(data={"sub": str(user.id)})
    return {"access_token": access_token, "token_type": "bearer"}


@app.get("/me", response_model=schemas.UserOut)
def read_current_user(current_user: models.User = Depends(auth.get_current_user)):
    return current_user


# --- Matières ---
@app.post("/subjects/", response_model=schemas.SubjectOut)
def create_subject(subject: schemas.SubjectCreate, db: Session = Depends(get_db)):
    db_subject = crud.get_subject_by_name(db, subject.name)
    if db_subject:
        raise HTTPException(status_code=400, detail="La matière existe déjà")
    return crud.create_subject(db, subject)


@app.get("/subjects/", response_model=List[schemas.SubjectOut])
def list_subjects(db: Session = Depends(get_db)):
    return db.query(models.Subject).all()


@app.post("/tutors/{tutor_id}/subjects", response_model=schemas.UserOut)
def assign_subjects_to_tutor(
    tutor_id: int,
    subject_ids: List[int] = Body(..., embed=True),
    db: Session = Depends(get_db),
):
    user = (
        db.query(models.User)
        .filter(models.User.id == tutor_id, models.User.is_tutor == True)
        .first()
    )
    if not user:
        raise HTTPException(status_code=404, detail="Tuteur non trouvé")
    try:
        updated = crud.add_subjects_to_tutor(db, user, subject_ids)
        return updated
    except Exception as e:
        raise HTTPException(status_code=400, detail=str(e))


# --- Demandes d'aide (étudiant) ---
@app.post("/help-requests/", response_model=schemas.HelpRequestOut)
def create_help_request(
    help_request: schemas.HelpRequestCreate,
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db),
):
    if not current_user or current_user.is_tutor:
        raise HTTPException(
            status_code=403, detail="Seuls les étudiants peuvent faire une demande d'aide"
        )
    hr = crud.create_help_request(db, current_user.id, help_request)

    # ===== Notifier les meilleurs tuteurs proches via FCM =====
    # 1) Trouver des tuteurs (en service) qui enseignent la matière
    tutors_q = db.query(models.User).filter(
        models.User.is_tutor == True,
        models.User.is_on_duty == True,
        models.User.subjects.any(models.Subject.id == hr.subject_id),
    )
    tutors = tutors_q.all()

    # 2) Trier par distance si lat/lon présents
    def _dist(t):
        if (hr.latitude is None or hr.longitude is None or
            t.latitude is None or t.longitude is None):
            return 1e9
        return crud.haversine(hr.latitude, hr.longitude, t.latitude, t.longitude)

    tutors.sort(key=_dist)
    top = tutors[:10]  # notifie les 10 meilleurs

    if top:
        # 3) Récupérer tokens FCM
        tutor_ids = [t.id for t in top]
        tokens = (
            db.query(models.DeviceToken)
            .filter(models.DeviceToken.user_id.in_(tutor_ids))
            .all()
        )
        if tokens:
            payload = {
                "type": "new_help_request",
                "help_request_id": str(hr.id),
                "mode": hr.mode or "",
                "subject_id": str(hr.subject_id),
            }
            try:
                send_to_tokens(
                    [t.token for t in tokens],
                    title="Nouvelle demande d’aide",
                    body=f"Demande en {help_request.subject_id}",
                    data=payload
                )
            except Exception:
                pass

    return hr


@app.get("/help-requests/", response_model=List[schemas.HelpRequestOut])
def list_help_requests(subject_id: int | None = None, db: Session = Depends(get_db)):
    return crud.get_help_requests(db, subject_id)


# ------------- INSTANT SESSION (manual capture) -------------
class InstantStartIn(BaseModel):
    help_request_id: int
    tutor_id: int
    currency: str = "cad"

@app.post("/instant/start")
def instant_start(body: InstantStartIn, db: Session = Depends(get_db), current_user: models.User = Depends(auth.get_current_user)):
    # Auth: le tuteur qui démarre
    if not current_user.is_tutor or current_user.id != body.tutor_id:
        raise HTTPException(status_code=403, detail="Forbidden")

    hr = db.query(models.HelpRequest).filter(models.HelpRequest.id == body.help_request_id).first()
    if not hr:
        raise HTTPException(status_code=404, detail="HelpRequest not found")

    # 1) création du booking instantané
    booking = crud.create_instant_booking(db, student_id=hr.student_id, tutor_id=body.tutor_id, help_request_id=body.help_request_id)

    # 2) montant autorisé max (exemple: 60 CAD) — à adapter
    amount_cents = 6000
    pi = payments.create_payment_intent_manual(
        amount_cents=amount_cents,
        currency=body.currency,
        metadata={"booking_id": str(booking.id), "mode": "instant"}
    )
    crud.set_booking_payment_intent(db, booking, payment_intent_id=pi["id"])
    return {"booking_id": booking.id, "client_secret": pi["client_secret"], "amount_cents": amount_cents, "currency": body.currency}

class InstantCompleteIn(BaseModel):
    booking_id: int
    duration_seconds: int
    currency: str = "cad"

@app.post("/instant/complete")
def instant_complete(body: InstantCompleteIn, db: Session = Depends(get_db), current_user: models.User = Depends(auth.get_current_user)):
    booking = db.query(models.Booking).filter(models.Booking.id == body.booking_id).first()
    if not booking:
        raise HTTPException(status_code=404, detail="Booking not found")
    if current_user.id not in (booking.tutor_id, booking.student_id):
        raise HTTPException(status_code=403, detail="Forbidden")

    # Calcule minutes facturables (arrondi au 5 min sup.)
    mins = max(5, (body.duration_seconds + 299) // 300 * 5)
    rate_cents = booking.tutor.hourly_rate_cents or 3000
    amount_cents = (rate_cents * mins) // 60

    if not booking.payment_intent_id:
        raise HTTPException(status_code=400, detail="No PaymentIntent on booking")

    cap = payments.capture_payment_intent(payment_intent_id=booking.payment_intent_id, amount_cents=amount_cents)
    crud.complete_instant_booking(db, booking)

    return {"status": "captured", "captured_cents": amount_cents, "minutes": mins}


# --- Géolocalisation de l'utilisateur ---
class LocationUpdate(BaseModel):
    latitude: float
    longitude: float


@app.put("/me/location", response_model=schemas.UserOut)
def update_location(
    location: LocationUpdate,
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db),
):
    return crud.update_user_location(
        db, current_user, location.latitude, location.longitude
    )


# --- Prochain examen (étudiant) ---
@app.put("/me/next-exam", response_model=schemas.UserOut)
def set_next_exam(
    body: schemas.NextExamUpdate,
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db),
):
    current_user.next_exam_subject = body.subject
    current_user.next_exam_date = body.date
    db.commit()
    db.refresh(current_user)
    return current_user


# --- Disponibilités tuteur (CRUD simple + remplacement hebdo) ---
@app.post("/tutors/{tutor_id}/availabilities/", response_model=schemas.AvailabilityOut)
def add_availability(
    tutor_id: int,
    availability: schemas.AvailabilityCreate,
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db),
):
    if not current_user.is_tutor or current_user.id != tutor_id:
        raise HTTPException(status_code=403, detail="Non autorisé")
    return crud.create_availability(db, tutor_id, availability)


@app.get("/tutors/{tutor_id}/availabilities/", response_model=List[schemas.AvailabilityOut])
def list_tutor_availabilities(tutor_id: int, db: Session = Depends(get_db)):
    return crud.get_tutor_availabilities(db, tutor_id)


@app.put("/tutors/me/weekly-availability", response_model=List[schemas.AvailabilityOut])
def set_weekly_availability(
    body: schemas.WeeklyAvailabilityUpdate,
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db),
):
    if not current_user.is_tutor:
        raise HTTPException(status_code=403, detail="Réservé aux tuteurs")
    return crud.replace_weekly_availability(db, current_user.id, body)


# --- Booking (création côté étudiant) ---
@app.post("/bookings/", response_model=schemas.BookingOut)
def create_booking(
    booking: schemas.BookingCreate,
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db)
):
    if current_user.is_tutor:
        raise HTTPException(status_code=403, detail="Un tuteur ne peut pas réserver une séance")

    # 1) Crée le booking "vide" (comme tu le fais déjà)
    db_booking = crud.create_booking(db, current_user.id, booking)

    # 2) Récupère le tuteur + un subject (MVP: le 1er)
    tutor = db.query(models.User).filter(models.User.id == db_booking.tutor_id).first()
    subj = tutor.subjects[0] if tutor and tutor.subjects else None
    if not subj:
        raise HTTPException(status_code=400, detail="Ce tuteur n'a pas de matière associée")

    # 3) Localisation student (fallback Montréal si absent)
    if current_user.latitude is None or current_user.longitude is None:
        lat, lon = 45.5017, -73.5673
    else:
        lat, lon = current_user.latitude, current_user.longitude

    # 4) Durée (MVP)
    duration_min = 60

    # 5) Mode depuis l’Availability
    av = db.query(models.Availability).filter(models.Availability.id == db_booking.availability_id).first()
    mode = "in_person" if (av and av.is_in_person) else "online"

    # 6) Appel de pricing (⚠️ noms d’arguments alignés avec le CRUD)
    raw_quote = crud.estimate_price_cents(
        db=db,
        subject_id=subj.id,
        latitude=lat,
        longitude=lon,
        duration_min=duration_min,
        mode=mode,
        desired_day_of_week=av.day_of_week if av else None,
        desired_start_time=av.start_time if av else None,
        desired_end_time=av.end_time if av else None,
        alpha=0.5,
    )

    # 7) NORMALISATION -> format attendu par apply_quote_to_booking
    if "estimated_total_cents" in (raw_quote or {}):
        quote = raw_quote  # déjà normalisé (ex: si tu utilises la route /pricing/estimate en interne)
    else:
        parts = (raw_quote or {}).get("parts", {}) or {}

        base_per_hour_cents = int(parts.get("base_per_hour_cents") or 0)
        mode_mult           = float(parts.get("mode_mult") or 1.0)
        surge_mult          = float(parts.get("surge_mult") or 1.0)
        duration_hours      = float(parts.get("duration_hours") or max(0.25, duration_min / 60.0))

        hourly_cents = int(round(base_per_hour_cents * mode_mult * surge_mult))
        estimated_total_cents = int(raw_quote.get("price_cents") or round(hourly_cents * duration_hours))

        quote = {
            "subject_id": subj.id,
            "base_hourly_cents": base_per_hour_cents,
            "surge_multiplier": surge_mult,
            "mode_surcharge_pct": round((mode_mult - 1.0) * 100.0, 2),
            "hourly_cents": hourly_cents,
            "estimated_total_cents": estimated_total_cents,
            "scarcity_index": float(parts.get("scarcity_index", 0.0)),
            "supply_count": int(parts.get("supply", 0)),
            "demand_count": int(parts.get("demand", 0)),
        }

    # 8) Applique le devis au booking
    crud.apply_quote_to_booking(db, db_booking, quote, platform_fee_rate=0.2)

    db.commit()
    db.refresh(db_booking)
    return db_booking


@app.get("/bookings/me", response_model=List[schemas.BookingOut])
def get_my_bookings(
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db),
):
    return crud.get_bookings_for_user(
        db, current_user.id, is_tutor=current_user.is_tutor
    )


# --- Recherche tuteurs ---
@app.get("/tutors/search", response_model=List[schemas.UserOut])
def search_tutors_by_subject(subject_id: int, db: Session = Depends(get_db)):
    tutors = (
        db.query(models.User)
        .filter(
            models.User.is_tutor == True,
            models.User.subjects.any(models.Subject.id == subject_id),
        )
        .all()
    )
    return tutors


@app.get("/tutors/advanced-search", response_model=List[schemas.TutorSearchResultOut])
def advanced_search_tutors(
    subject_id: int,
    latitude: float,
    longitude: float,
    max_distance_km: float = 20,
    desired_day_of_week: Optional[int] = None,
    desired_start_time: Optional[dtime] = None,
    desired_end_time: Optional[dtime] = None,
    mode: Optional[str] = None,
    on_duty_only: bool = False,
    db: Session = Depends(get_db),
):
    if mode is not None:
        mode = mode.lower()
        if mode not in ("online", "in_person", "hybrid"):
            raise HTTPException(
                status_code=400, detail="mode doit être online|in_person|hybrid"
            )

    tutors_q = db.query(models.User).filter(
        models.User.is_tutor == True,
        models.User.subjects.any(models.Subject.id == subject_id),
    )
    if on_duty_only:
        tutors_q = tutors_q.filter(models.User.is_on_duty == True)

    results: List[schemas.TutorSearchResultOut] = []
    for tutor in tutors_q:
        if (
            desired_day_of_week is not None
            and desired_start_time
            and desired_end_time
        ):
            available = [
                av
                for av in tutor.availabilities
                if av.day_of_week == desired_day_of_week
                and av.start_time <= desired_start_time
                and av.end_time >= desired_end_time
            ]
            if mode == "online":
                available = [av for av in available if av.is_online]
            elif mode == "in_person":
                available = [av for av in available if av.is_in_person]
            elif mode == "hybrid":
                available = [av for av in available if av.is_online and av.is_in_person]

            if not available:
                continue

        if tutor.latitude is None or tutor.longitude is None:
            continue

        dist = crud.haversine(latitude, longitude, tutor.latitude, tutor.longitude)
        if dist > max_distance_km:
            continue

        avg_rating = crud.get_tutor_average_rating(db, tutor.id)
        results.append(
            schemas.TutorSearchResultOut(
                tutor=tutor, distance_km=round(dist, 2), average_rating=avg_rating
            )
        )

    results.sort(key=lambda r: ((r.average_rating or 0), -r.distance_km), reverse=True)
    return results


@app.get("/__routes__")
def list_routes():
    return sorted([getattr(r, "path", str(r)) for r in app.routes])


# --- Matching tuteur ---
# @app.get("/tutors/me/matches", response_model=List[schemas.HelpRequestMatchOut])
# def tutor_matches(
#     max_distance_km: float = 20.0,
#     include_without_location: bool = False,
#     mode: Optional[str] = None,  # "online" | "in_person" | "hybrid"
#     desired_day_of_week: Optional[int] = None,
#     desired_start_time: Optional[dtime] = None,
#     desired_end_time: Optional[dtime] = None,
#     sort_by: str = "distance",  # "distance" | "date"
#     order: str = "asc",  # "asc" | "desc"
#     page: int = 1,
#     page_size: int = 20,
#     current_user: models.User = Depends(auth.get_current_user),
#     db: Session = Depends(get_db),
# ):
#     if not current_user.is_tutor:
#         raise HTTPException(status_code=403, detail="Réservé aux tuteurs")

#     pairs = crud.get_tutor_matches_advanced(
#         db,
#         current_user,
#         max_distance_km=max_distance_km,
#         include_without_location=include_without_location,
#         mode=mode,
#         desired_day_of_week=desired_day_of_week,
#         desired_start_time=desired_start_time,
#         desired_end_time=desired_end_time,
#         sort_by=sort_by,
#         order=order,
#     )

#     start = (page - 1) * page_size
#     end = start + page_size
#     page_pairs = pairs[start:end]

#     return [
#         schemas.HelpRequestMatchOut(request=p[0], distance_km=p[1]) for p in page_pairs
#     ]


# --- Actions tuteur sur booking ---
class BookingAction(BaseModel):
    action: str  # "confirm" | "cancel" | "complete"
    actual_duration_min: int | None = None  # pour "complete"


@app.patch("/bookings/{booking_id}", response_model=schemas.BookingOut)
def patch_booking_status(
    booking_id: int,
    body: BookingAction,
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db),
):
    b = db.query(models.Booking).filter(models.Booking.id == booking_id).first()
    if not b:
        raise HTTPException(status_code=404, detail="Booking introuvable")
    if current_user.id != b.tutor_id:
        raise HTTPException(status_code=403, detail="Non autorisé")

    if body.action == "confirm":
        if b.status != "pending":
            raise HTTPException(status_code=400, detail="Mauvais état")
        b.status = "confirmed"

    elif body.action == "cancel":
        if b.status in ("completed", "cancelled"):
            raise HTTPException(status_code=400, detail="Déjà terminé/annulé")
        b.status = "cancelled"

    elif body.action == "complete":
        if b.status != "confirmed":
            raise HTTPException(status_code=400, detail="Doit être confirmé d'abord")
        duration = body.actual_duration_min or 60
        hourly = b.booked_hourly_cents or b.final_price_cents or 0
        if hourly and b.booked_hourly_cents:
            new_total = int(ceil(hourly * (duration / 60)))
            fee = int(ceil(new_total * 0.2))
            payout = new_total - fee
            b.final_price_cents = new_total
            b.platform_fee_cents = fee
            b.tutor_payout_cents = payout
            # TODO Stripe: capture / refund partiels selon delta
        b.status = "completed"
    else:
        raise HTTPException(status_code=400, detail="Action invalide")

    db.add(b)
    db.commit()
    db.refresh(b)
    return b


# --- Estimation tarifaire (corrigée) ---
@app.get("/pricing/estimate", response_model=schemas.PriceEstimateOut)
def pricing_estimate(
    subject_id: int = Query(...),
    latitude: float = Query(...),
    longitude: float = Query(...),
    duration_min: int = Query(..., ge=15, le=240),
    mode: str = Query("online", pattern="^(online|in_person|hybrid)$"),
    desired_day_of_week: int | None = None,
    desired_start_time: dtime | None = None,
    desired_end_time: dtime | None = None,
    alpha: float = Query(0.5, ge=0.0, le=1.0),
    db: Session = Depends(get_db),
):
    # Normalise le "hybrid"
    _mode = "online" if mode == "hybrid" else mode

    # 1) Appel CRUD (conserve ta logique interne actuelle)
    raw = crud.estimate_price_cents(
        db=db,
        subject_id=subject_id,
        latitude=latitude,
        longitude=longitude,
        duration_min=duration_min,
        mode=_mode,
        desired_day_of_week=desired_day_of_week,
        desired_start_time=desired_start_time,
        desired_end_time=desired_end_time,
        alpha=alpha,
    )

    # 2) Sécurise l’accès aux clés attendues
    parts = (raw or {}).get("parts", {}) or {}
    base_per_hour_cents = int(parts.get("base_per_hour_cents", 0))
    mode_mult = float(parts.get("mode_mult", 1.0))
    surge_mult = float(parts.get("surge_mult", 1.0))
    scarcity_index = float(parts.get("scarcity_index", 0.0))
    supply = int(parts.get("supply", 0))
    demand = int(parts.get("demand", 0))
    duration_hours = float(parts.get("duration_hours", max(0.25, duration_min / 60.0)))

    # 3) Calcule les champs que ton schema attend
    #    - surcharge mode en pourcentage (ex: 1.10 -> 10.0)
    mode_surcharge_pct = round((mode_mult - 1.0) * 100.0, 2)

    #    - tarif horaire après multiplicateurs
    hourly_cents = int(round(base_per_hour_cents * mode_mult * surge_mult))

    #    - total estimé (tu peux aussi prendre raw["price_cents"] si tu préfères garder la valeur CRUD)
    estimated_total_cents = int(raw.get("price_cents", round(hourly_cents * duration_hours)))

    # 4) Retourne EXACTEMENT les clés exigées par PriceEstimateOut
    return {
        "subject_id": subject_id,
        "base_hourly_cents": base_per_hour_cents,
        "surge_multiplier": surge_mult,
        "mode_surcharge_pct": mode_surcharge_pct,
        "hourly_cents": hourly_cents,
        "estimated_total_cents": estimated_total_cents,
        "scarcity_index": scarcity_index,
        "supply_count": supply,
        "demand_count": demand,
    }


# --- Réglages tuteur ---
@app.put("/tutors/me/settings", response_model=schemas.UserOut)
def update_my_tutor_settings(
    body: schemas.TutorSettingsUpdate,
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db),
):
    if not current_user.is_tutor:
        raise HTTPException(status_code=403, detail="Réservé aux tuteurs")
    return crud.update_tutor_settings(
        db, current_user.id, service_radius_km=body.service_radius_km
    )


@app.put("/tutors/me/status", response_model=schemas.UserOut)
def update_my_tutor_status(
    body: schemas.TutorStatusUpdate,
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db),
):
    if not current_user.is_tutor:
        raise HTTPException(status_code=403, detail="Réservé aux tuteurs")
    return crud.update_tutor_status(db, current_user, is_on_duty=body.is_on_duty)


# --- Profil public tuteur ---
@app.get("/tutors/{tutor_id}/profile", response_model=schemas.TutorProfileOut)
def get_tutor_profile(tutor_id: int, db: Session = Depends(get_db)):
    res = crud.get_tutor_profile(db, tutor_id)
    if not res:
        raise HTTPException(status_code=404, detail="Tuteur introuvable")
    u, avg, cnt = res
    return {
        "id": u.id,
        "first_name": u.first_name,
        "last_name": u.last_name,
        "email": u.email,
        "bio": u.bio,
        "hourly_rate_cents": u.hourly_rate_cents,
        "subjects": u.subjects,
        "average_rating": avg,
        "reviews_count": cnt,
    }


# --- Stripe: création PaymentIntent à partir du booking ---
@app.post("/payments/create-intent")
def create_payment_intent(
    body: schemas.CreatePaymentIntentIn = Body(...),
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db),
):
    stripe.api_key = os.getenv("STRIPE_SECRET_KEY")
    if not stripe.api_key:
        raise HTTPException(status_code=500, detail="STRIPE_SECRET_KEY manquante")

    booking = db.query(models.Booking).filter(models.Booking.id == body.booking_id).first()
    if not booking:
        raise HTTPException(status_code=404, detail="Réservation introuvable")

    tutor = db.query(models.User).filter(models.User.id == booking.tutor_id).first()
    if not tutor:
        raise HTTPException(status_code=404, detail="Tuteur introuvable")

    amount_cents = booking.final_price_cents or booking.quoted_price_cents
    if not amount_cents:
        raise HTTPException(
            status_code=400, detail="Montant indisponible pour cette réservation"
        )
    currency = booking.currency or "cad"

    try:
        intent = stripe.PaymentIntent.create(
            amount=int(amount_cents),
            currency=currency,
            automatic_payment_methods={"enabled": True},
            metadata={
                "booking_id": str(booking.id),
                "tutor_id": str(tutor.id),
                "student_id": str(booking.student_id),
            },
        )
    except stripe.error.StripeError as e:
        msg = getattr(e, "user_message", None) or str(e)
        raise HTTPException(status_code=400, detail=f"Stripe: {msg}")

    booking.payment_intent_id = intent.id
    db.add(booking)
    db.commit()

    return {"client_secret": intent.client_secret, "payment_intent_id": intent.id}


# --- Devices FCM ---
@app.post("/me/devices", response_model=schemas.DeviceTokenOut)
def register_device(
    device: schemas.DeviceTokenIn,
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db),
):
    row = crud.register_device_token(
        db, current_user, token=device.token, platform=device.platform
    )
    return row

# --- DEBUG FCM / DEVICES ---
@app.get("/me/devices")
def list_my_devices(current_user: models.User = Depends(auth.get_current_user), db: Session = Depends(get_db)):
    rows = db.query(models.DeviceToken).filter(models.DeviceToken.user_id == current_user.id).all()
    return [{"id": r.id, "token": r.token, "platform": r.platform} for r in rows]

@app.post("/debug/ping-fcm")
def debug_ping_fcm(
    help_request_id: int = Body(..., embed=True),
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db),
):
    rows = db.query(models.DeviceToken).filter(models.DeviceToken.user_id == current_user.id).all()
    if not rows:
        return {"sent": 0, "detail": "aucun token pour cet utilisateur"}
    payload = {"type":"new_help_request", "help_request_id": str(help_request_id)}
    results = send_to_tokens([r.token for r in rows], "Test FCM", "Ping", data=payload)
    return {"sent": len(rows), "results": results}
