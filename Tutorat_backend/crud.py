# crud.py — logique métier (création/lecture/modif)

from __future__ import annotations

from typing import List, Tuple, Optional, Union, Mapping
#from datetime import time as dtime, datetime
from datetime import datetime, timedelta, time
from math import radians, sin, cos, sqrt, atan2

from sqlalchemy.orm import Session
from sqlalchemy import func
from passlib.context import CryptContext

from models import Availability, Booking, User, Subject, Review, HelpRequest, DeviceToken
from schemas import (
    AvailabilityCreate, BookingCreate, ReviewCreate, UserCreate, SubjectCreate,
    HelpRequestCreate, WeeklyAvailabilityUpdate, CreatePaymentIntentIn
)
from math import ceil
from sqlalchemy import and_

# Hash des mots de passe
pwd_context = CryptContext(schemes=["bcrypt"], deprecated="auto")


# -----------------------------
# Auth / Users
# -----------------------------
def get_user_by_email(db: Session, email: str):
    return db.query(User).filter(User.email == email).first()

def get_user_by_google_id(db: Session, google_id: str):
    return db.query(User).filter(User.google_id == google_id).first()

def authenticate_user(db: Session, email: str, password: str):
    user = get_user_by_email(db, email)
    if not user or not user.hashed_password:
        return None
    if not pwd_context.verify(password, user.hashed_password):
        return None
    return user

def create_user(db: Session, user: UserCreate):
    if user.google_id:
        db_user = User(
            email=user.email,
            google_id=user.google_id,
            is_tutor=user.is_tutor,
            hashed_password=None,
            first_name=user.first_name,
            last_name=user.last_name
        )
    else:
        hashed_password = pwd_context.hash(user.password)
        db_user = User(
            email=user.email,
            hashed_password=hashed_password,
            is_tutor=user.is_tutor,
            first_name=user.first_name,
            last_name=user.last_name
        )
    db.add(db_user)
    db.commit()
    db.refresh(db_user)

    # Associer des matières si tuteur
    if user.is_tutor and user.subjects:
        add_subjects_to_tutor(db, db_user, user.subjects)

    return db_user


# -----------------------------
# Subjects
# -----------------------------
def get_subject_by_name(db: Session, name: str):
    return db.query(Subject).filter(Subject.name == name).first()

def get_subject(db: Session, subject_id: int):
    return db.query(Subject).filter(Subject.id == subject_id).first()

def create_subject(db: Session, subject: SubjectCreate):

    # si SubjectCreate n’a pas encore ces champs, donne des défauts
    diff = getattr(subject, 'difficulty', None) or 1
    win  = getattr(subject, 'demand_window_minutes', None) or 60

    db_subject = Subject(name=subject.name, difficulty=diff, demand_window_minutes=win)
    db.add(db_subject)
    db.commit()
    db.refresh(db_subject)
    return db_subject

def add_subjects_to_tutor(db: Session, user: User, subject_ids: list):
    user.subjects = [get_subject(db, sid) for sid in subject_ids]
    db.commit()
    db.refresh(user)
    return user


# -----------------------------
# Help Requests
# -----------------------------
def create_help_request(db: Session, student_id: int, help_request: HelpRequestCreate):
    db_request = HelpRequest(
        student_id=student_id,
        subject_id=help_request.subject_id,
        description=help_request.description,
        latitude=help_request.latitude,
        longitude=help_request.longitude,
        objective=help_request.objective,
        duration_min=help_request.duration_min,
        budget_cents=help_request.budget_cents,
        mode=help_request.mode
    )
    db.add(db_request)
    db.commit()
    db.refresh(db_request)
    return db_request

def get_help_requests(db: Session, subject_id: int = None):
    q = db.query(HelpRequest)
    if subject_id:
        q = q.filter(HelpRequest.subject_id == subject_id)
    return q.all()


# -----------------------------
# Location / Settings
# -----------------------------
def update_user_location(db: Session, user_or_id: Union[User, int], latitude: float, longitude: float) -> User:
    user_id = user_or_id.id if isinstance(user_or_id, User) else int(user_or_id)
    db_user = db.get(User, user_id)
    if db_user is None:
        raise Exception("Utilisateur introuvable")
    db_user.latitude = latitude
    db_user.longitude = longitude
    db.commit()
    db.refresh(db_user)
    return db_user

def update_tutor_settings(
    db: Session,
    user_or_id: Union[User, int],
    *,
    service_radius_km: Optional[float] = None
) -> User:
    user_id = user_or_id.id if isinstance(user_or_id, User) else int(user_or_id)
    db_user = db.get(User, user_id)
    if db_user is None:
        raise Exception("Utilisateur introuvable")

    if service_radius_km is not None:
        db_user.service_radius_km = float(service_radius_km)

    db.commit()
    db.refresh(db_user)
    return db_user

def update_tutor_status(
    db: Session,
    user_or_id: Union[User, int],
    *,
    is_on_duty: bool
) -> User:
    """
    Passe le tuteur 'en service' (style Uber) ou 'hors service'.
    Évite les problèmes d'instance détachée en re-chargeant via db.get().
    """
    user_id = user_or_id.id if isinstance(user_or_id, User) else int(user_or_id)
    db_user = db.get(User, user_id)
    if db_user is None:
        raise Exception("Utilisateur introuvable")
    db_user.is_on_duty = bool(is_on_duty)
    db.commit()
    db.refresh(db_user)
    return db_user

# -----------------------------
# Availability (créneaux)
# -----------------------------
def create_availability(db: Session, tutor_id: int, availability: AvailabilityCreate):
    db_avail = Availability(
        tutor_id=tutor_id,
        day_of_week=availability.day_of_week,
        start_time=availability.start_time,
        end_time=availability.end_time,
        is_online=availability.is_online,
        is_in_person=availability.is_in_person
    )
    db.add(db_avail)
    db.commit()
    db.refresh(db_avail)
    return db_avail

def get_tutor_availabilities(db: Session, tutor_id: int):
    return db.query(Availability).filter(Availability.tutor_id == tutor_id).all()

# --- Profil public tuteur ---
def get_tutor_profile(db: Session, tutor_id: int):
    u = db.query(User).filter(User.id == tutor_id, User.is_tutor == True).first()
    if not u: return None
    # agrégats d’avis
    q = db.query(func.avg(Review.rating), func.count(Review.id)).filter(Review.tutor_id == tutor_id).first()
    avg = float(q[0]) if q and q[0] is not None else None
    cnt = int(q[1]) if q and q[1] is not None else 0
    # charge subjects (lazy) si besoin
    _ = u.subjects
    # on renverra l’objet u + champs dérivés séparément côté route
    return u, avg, cnt

# --- Validation planning et remplacement ---
def _validate_intervals(intervals):
    """ intervals: list of (start_time, end_time) as time objects. """
    # 1) fin > début
    for s, e in intervals:
        if not (e > s):
            raise ValueError("Chaque créneau doit avoir end_time > start_time.")
    # 2) pas de chevauchement
    sorted_itv = sorted(intervals, key=lambda x: x[0])
    for i in range(len(sorted_itv)-1):
        if sorted_itv[i][1] > sorted_itv[i+1][0]:
            raise ValueError("Des créneaux se chevauchent sur une même journée.")


def replace_weekly_availability(
    db: Session,
    tutor_id: int,
    weekly: WeeklyAvailabilityUpdate
) -> List[Availability]:
    """
    Remplace toutes les dispos du tuteur par un planning hebdomadaire.
    weekly.days = [
      {
        "day_of_week": 0..6,
        "is_online": bool,
        "is_in_person": bool,
        "intervals": [{"start_time": "HH:MM:SS", "end_time": "HH:MM:SS"}, ...]
      },
      ...
    ]
    """
    from datetime import time as T
    for day in weekly.days:
        pairs = [(itv.start_time, itv.end_time) for itv in day.intervals]
        _validate_intervals(pairs)

    # 1) Supprimer les anciennes dispos
    db.query(Availability).filter(Availability.tutor_id == tutor_id).delete(synchronize_session=False)

    # 2) Réinsérer les nouvelles
    to_add: List[Availability] = []
    for day in weekly.days:
        for itv in day.intervals:
            to_add.append(Availability(
                tutor_id=tutor_id,
                day_of_week=day.day_of_week,
                start_time=itv.start_time,
                end_time=itv.end_time,
                is_online=True if day.is_online is None else bool(day.is_online),
                is_in_person=True if day.is_in_person is None else bool(day.is_in_person),
            ))
    if to_add:
        db.add_all(to_add)
    db.commit()

    # 3) Retourner l’état final
    return db.query(Availability).filter(Availability.tutor_id == tutor_id).all()


# -----------------------------
# Bookings
# -----------------------------
def create_booking(db: Session, student_id: int, booking: BookingCreate):
    db_booking = Booking(
        student_id=student_id,
        tutor_id=booking.tutor_id,
        availability_id=booking.availability_id,
        scheduled_for=booking.scheduled_for,
        status="pending"
    )
    db.add(db_booking)
    db.commit()
    db.refresh(db_booking)
    return db_booking

# NEW — instant booking créé quand un tuteur rejoint une demande (mode “uber”)
def create_instant_booking(db: Session, *, student_id: int, tutor_id: int, help_request_id: int) -> Booking:
    b = Booking(
        student_id=student_id,
        tutor_id=tutor_id,
        availability_id=None,
        scheduled_for=datetime.utcnow(),
        status="confirmed",
        help_request_id=help_request_id,
    )
    db.add(b)
    db.commit()
    db.refresh(b)
    return b

def set_booking_payment_intent(db: Session, booking: Booking, *, payment_intent_id: str) -> Booking:
    booking.payment_intent_id = payment_intent_id
    db.commit(); db.refresh(booking)
    return booking

def complete_instant_booking(db: Session, booking: Booking) -> Booking:
    booking.status = "completed"
    booking.paid_at = datetime.utcnow()
    db.commit(); db.refresh(booking)
    return booking


def get_bookings_for_user(db: Session, user_id: int, is_tutor: bool = False):
    if is_tutor:
        return db.query(Booking).filter(Booking.tutor_id == user_id).all()
    else:
        return db.query(Booking).filter(Booking.student_id == user_id).all()

def compute_booking_amount_cents(db, booking):
    # Exemples : 1h par défaut à 30 CAD
    # -> ajuste avec ton vrai algo (matière, rareté, weekend, etc.)
    return 3000

def create_booking_for_help_request(
    db: Session,
    tutor: User,
    help_request_id: int,
    availability_id: int,
    scheduled_for: datetime
) -> Booking:
    hr = db.query(HelpRequest).filter(HelpRequest.id == help_request_id).first()
    if not hr:
        raise Exception("Demande introuvable")

    av = db.query(Availability).filter(
        Availability.id == availability_id,
        Availability.tutor_id == tutor.id
    ).first()
    if not av:
        raise Exception("Disponibilité introuvable")

    # Vérifie que l'heure choisie tombe dans la plage
    if av.start_time > scheduled_for.time() or av.end_time < scheduled_for.time():
        raise Exception("Horaire en dehors de la disponibilité sélectionnée")

    b = Booking(
        student_id=hr.student_id,
        tutor_id=tutor.id,
        availability_id=av.id,
        scheduled_for=scheduled_for,
        status="confirmed"  # accepté = confirmé
    )
    db.add(b)
    db.commit()
    db.refresh(b)
    return b

def update_booking_status(db: Session, booking_id: int, action: str, actor: User) -> Booking:
    b = db.query(Booking).filter(Booking.id == booking_id).first()
    if not b:
        raise Exception("Booking introuvable")

    if action == "confirm":
        if actor.id != b.tutor_id:
            raise Exception("Seul le tuteur peut confirmer")
        b.status = "confirmed"
    elif action == "cancel":
        if actor.id not in (b.tutor_id, b.student_id):
            raise Exception("Non autorisé")
        b.status = "cancelled"
    elif action == "complete":
        if actor.id != b.tutor_id:
            raise Exception("Seul le tuteur peut clore la séance")
        b.status = "completed"
    else:
        raise Exception("Action inconnue")

    db.commit()
    db.refresh(b)
    return b


# -----------------------------
# Distance / Matching
# -----------------------------
def haversine(lat1, lon1, lat2, lon2):
    R = 6371.0
    dlat = radians(lat2 - lat1)
    dlon = radians(lon2 - lon1)
    a = sin(dlat / 2)**2 + cos(radians(lat1)) * cos(radians(lat2)) * sin(dlon / 2)**2
    c = 2 * atan2(sqrt(a), sqrt(1 - a))
    return R * c

def get_tutor_matches(
    db: Session,
    tutor: User,
    max_distance_km: float = 20.0,
    include_without_location: bool = False
) -> List[Tuple[HelpRequest, Optional[float]]]:
    subject_ids = [s.id for s in tutor.subjects]
    if not subject_ids:
        return []

    q = db.query(HelpRequest).filter(HelpRequest.subject_id.in_(subject_ids)).order_by(HelpRequest.created_at.desc())

    results: List[Tuple[HelpRequest, Optional[float]]] = []
    for hr in q.all():
        if (
            tutor.latitude is not None and tutor.longitude is not None and
            hr.latitude is not None and hr.longitude is not None
        ):
            d = haversine(tutor.latitude, tutor.longitude, hr.latitude, hr.longitude)
            if d <= max_distance_km:
                results.append((hr, round(d, 2)))
        else:
            if include_without_location:
                results.append((hr, None))
    return results

def _tutor_covers_window(tutor: User, day_of_week: int, start: dtime, end: dtime) -> bool:
    for a in tutor.availabilities:
        if a.day_of_week == day_of_week and a.start_time <= start and a.end_time >= end:
            return True
    return False

def get_tutor_matches_advanced(
    db: Session,
    tutor: User,
    *,
    max_distance_km: float = 20.0,
    include_without_location: bool = False,
    mode: Optional[str] = None,  # "online" | "in_person" | "hybrid"
    desired_day_of_week: Optional[int] = None,
    desired_start_time: Optional[dtime] = None,
    desired_end_time: Optional[dtime] = None,
    sort_by: str = "distance",   # "distance" | "date"
    order: str = "asc",          # "asc" | "desc"
) -> List[Tuple[HelpRequest, Optional[float]]]:

    eff_radius = float(max_distance_km)
    if getattr(tutor, "service_radius_km", None) is not None:
        try:
            eff_radius = min(eff_radius, float(tutor.service_radius_km))
        except Exception:
            pass
    if eff_radius < 0:
        eff_radius = 0.0

    subject_ids = [s.id for s in tutor.subjects]
    if not subject_ids:
        return []

    q = db.query(HelpRequest).filter(HelpRequest.subject_id.in_(subject_ids))
    if mode:
        q = q.filter(HelpRequest.mode == mode)

    candidates = q.all()

    results: List[Tuple[HelpRequest, Optional[float]]] = []
    for hr in candidates:
        dist_ok = True
        dist_val: Optional[float] = None

        if (
            tutor.latitude is not None and tutor.longitude is not None and
            hr.latitude is not None and hr.longitude is not None
        ):
            d = haversine(tutor.latitude, tutor.longitude, hr.latitude, hr.longitude)
            if d <= eff_radius:
                dist_val = round(d, 2)
            else:
                dist_ok = False
        else:
            if include_without_location:
                dist_val = None
            else:
                dist_ok = False

        if not dist_ok:
            continue

        if desired_day_of_week is not None and desired_start_time and desired_end_time:
            if not _tutor_covers_window(tutor, desired_day_of_week, desired_start_time, desired_end_time):
                continue

        results.append((hr, dist_val))

    if sort_by == "date":
        results.sort(key=lambda p: p[0].created_at, reverse=(order == "desc"))
    else:
        def dist_key(p):
            if p[1] is None:
                return float("inf") if order == "asc" else float("-inf")
            return p[1]
        results.sort(key=dist_key, reverse=(order == "desc"))

    return results


# table des bases horaires par difficulté (CAD/h)
BASE_BY_DIFFICULTY = {
    1: 1500,  # 15.00 CAD
    2: 2000,
    3: 2500,
    4: 3000,
    5: 4000,  # 40.00 CAD
}

def _supply_list(db: Session, subject_id: int):
    from models import User, Subject
    return db.query(User).filter(
        User.is_tutor == True,
        User.latitude.isnot(None),
        User.longitude.isnot(None),
        User.subjects.any(Subject.id == subject_id)
    ).all()

def _count_supply(db: Session, subject_id: int, lat: float, lon: float, radius_km: float,
                  day_of_week=None, start_time=None, end_time=None, mode=None, on_duty_only=True) -> tuple[int, list]:
    tutors = _supply_list(db, subject_id)
    kept = []
    for t in tutors:
        if on_duty_only and hasattr(t, "is_on_duty") and not t.is_on_duty:
            continue
        if haversine(lat, lon, t.latitude, t.longitude) > radius_km:
            continue
        if day_of_week is not None and start_time and end_time:
            ok = False
            for av in t.availabilities:
                if av.day_of_week != day_of_week: 
                    continue
                if mode == "online" and not av.is_online: 
                    continue
                if mode == "in_person" and not av.is_in_person: 
                    continue
                if av.start_time <= start_time and av.end_time >= end_time:
                    ok = True; break
            if not ok: 
                continue
        kept.append(t)
    return len(kept), kept

def _count_demand(db: Session, subject_id: int, lat: float, lon: float, radius_km: float, window_minutes: int) -> int:
    """
    # de HelpRequests récentes dans le rayon sur la matière
    """
    since = datetime.utcnow() - timedelta(minutes=window_minutes)
    reqs = db.query(HelpRequest).filter(
        HelpRequest.subject_id == subject_id,
        HelpRequest.created_at >= since,
        HelpRequest.latitude.isnot(None),
        HelpRequest.longitude.isnot(None),
    ).all()
    cnt = 0
    for r in reqs:
        if haversine(lat, lon, r.latitude, r.longitude) <= radius_km:
            cnt += 1
    return cnt

def _is_weekend(dow: int | None) -> bool:
    # dow: 0=Lun ... 6=Dim
    return dow in (5, 6)

def estimate_price_cents(
    db: Session,
    subject_id: int,
    latitude: float,
    longitude: float,
    duration_min: int,
    mode: str,  # "online" | "in_person" | "hybrid"
    desired_day_of_week: int | None = None,
    desired_start_time: time | None = None,
    desired_end_time: time | None = None,
    alpha: float = 0.30,  # sensibilité du surge
):
    """
    Calcule un prix estimé (cents) = base(difficulté)*durée * mode * surge(offre/demande).
    Corrige le bug tuple en utilisant .scalar() (entier) et pas .first() (tuple).
    """
    # 1) récupérer la matière + defaults robustes
    subj = db.query(Subject).filter(Subject.id == subject_id).first()
    if not subj:
        raise Exception("Subject not found")

    difficulty = int(subj.difficulty or 1)
    window_min = int(subj.demand_window_minutes or 60)

    # 2) compteur OFFRE (supply) = nb de tuteurs éligibles
    #    - tuteur
    #    - enseigne la matière
    #    - si filtre horaire: disponible dans le créneau
    # NOTE: .scalar() renvoie un int, pas un tuple.
    supply_q = db.query(func.count(User.id)).filter(
        User.is_tutor == True,
        User.subjects.any(Subject.id == subject_id),
    )

    if desired_day_of_week is not None and desired_start_time and desired_end_time:
        supply_q = (
            db.query(func.count(User.id))
            .join(Availability, Availability.tutor_id == User.id)
            .filter(
                User.is_tutor == True,
                User.subjects.any(Subject.id == subject_id),
                Availability.day_of_week == desired_day_of_week,
                Availability.start_time <= desired_start_time,
                Availability.end_time >= desired_end_time,
            )
        )

    # Si "in_person", on exige une géoloc (sinon l’offre pure peut rester)
    if mode == "in_person":
        supply_q = supply_q.filter(User.latitude.isnot(None), User.longitude.isnot(None))

    supply = supply_q.scalar() or 0  # <-- ENTIER

    # 3) compteur DEMANDE (demand) = nb de demandes récentes (fenêtre glissante)
    since = datetime.utcnow() - timedelta(minutes=window_min)
    demand_q = db.query(func.count(HelpRequest.id)).filter(
        HelpRequest.subject_id == subject_id,
        HelpRequest.created_at >= since,
    )
    demand = demand_q.scalar() or 0  # <-- ENTIER

    # 4) base par difficulté (exemple simple ; ajuste à ton barème)
    base_per_hour_cents = {
        1: 2500,  # 25.00 $
        2: 3000,
        3: 3500,
        4: 4000,
        5: 4500,  # 45.00 $
    }.get(difficulty, 3000)

    duration_hours = max(duration_min / 60.0, 0.5)  # minimum 30min facturable
    base_price = int(round(base_per_hour_cents * duration_hours))

    # 5) multiplicateur mode
    mode_mult = 1.0
    if mode == "in_person":
        mode_mult = 1.10  # 10% pour le déplacement
    elif mode == "hybrid":
        mode_mult = 1.05

    # 6) surge dynamique (offre/demande) — CORRIGÉ avec entiers
    scarcity_index = (demand + 1) / (supply + 1)  # évite /0 et lisse
    surge_mult = 1 + alpha * (scarcity_index - 1)

    # 7) prix final (arrondi entier)
    price_cents = int(round(base_price * mode_mult * surge_mult))

    return {
        "price_cents": price_cents,
        "parts": {
            "base_per_hour_cents": base_per_hour_cents,
            "duration_hours": duration_hours,
            "mode_mult": mode_mult,
            "surge_mult": surge_mult,
            "difficulty": difficulty,
            "window_min": window_min,
            "supply": int(supply),
            "demand": int(demand),
            "scarcity_index": float(scarcity_index),
        },
    }
#Ancienne methode estimate_price_cents
#     db: Session, subject_id: int, lat: float, lon: float,
#     duration_min: int, mode: str = "online",
#     radius_km: float = 15, alpha: float = 0.5,
#     day_of_week: int | None = None, start_time=None, end_time=None,
#     currency: str = "cad"
# ) -> dict:
#     # base horaire
#     subj = db.query(Subject).filter(Subject.id == subject_id).first()
#     if not subj:
#         raise Exception("Matière introuvable")
#     base_hourly = BASE_BY_DIFFICULTY.get(subj.difficulty or 3, 2500)

#     # offre / demande locales
#     supply = _count_supply(db, subject_id, lat, lon, radius_km, day_of_week, start_time, end_time, mode, on_duty_only=True)
#     demand = _count_demand(db, subject_id, lat, lon, radius_km, window_minutes=subj.demand_window_minutes or 120)
#     scarcity_index = (demand + 1) / (supply + 1)

#     surge = 1.0 + alpha * (scarcity_index - 1.0)
#     surge = max(1.0, min(2.0, surge))  # clamp 1x → 2x

#            # α clampé
#     alpha = max(0.0, min(1.0, alpha))
#     surge = 1.0 + alpha * (scarcity_index - 1.0)
#     surge = max(1.0, min(2.0, surge))

#     # mode surcharge
#     mode_pct = 15 if mode == "in_person" else 0
#     weekend_pct = 10 if _is_weekend(day_of_week) else 0
    
#     #Horaire estime
#     hourly = int(ceil(base_hourly * surge * (1 + mode_pct / 100) * (1 + weekend_pct / 100)))
#     total = int(ceil(hourly * (duration_min / 60)))

#     return {
#         "subject_id": subject_id,
#         "base_hourly_cents": base_hourly,
#         "surge_multiplier": round(surge, 2),
#         "mode_surcharge_pct": mode_pct,
#         "hourly_cents": hourly,
#         "estimated_total_cents": total,
#         "scarcity_index": round(scarcity_index, 2),
#         "supply_count": supply,
#         "demand_count": demand,
#         "currency": currency.lower()
#     }


def _normalize_quote_for_apply(quote: Mapping | None,
                               fallback_subject_id: Optional[int] = None) -> dict:
    """
    Accepte soit:
      - format 'normalisé' (keys: estimated_total_cents, hourly_cents, ...),
      - format 'raw' (keys: price_cents + parts{ base_per_hour_cents, mode_mult, surge_mult, duration_hours, ... }).
    Retourne toujours le format normalisé attendu par apply_quote_to_booking.
    """
    if not quote:
        return {
            "subject_id": fallback_subject_id,
            "base_hourly_cents": 0,
            "surge_multiplier": 1.0,
            "mode_surcharge_pct": 0.0,
            "hourly_cents": 0,
            "estimated_total_cents": 0,
            "scarcity_index": 0.0,
            "supply_count": 0,
            "demand_count": 0,
        }

    # Cas déjà normalisé
    if "estimated_total_cents" in quote:
        out = dict(quote)
        if out.get("subject_id") is None and fallback_subject_id is not None:
            out["subject_id"] = fallback_subject_id
        # coercions defensives
        out["base_hourly_cents"]     = int(out.get("base_hourly_cents") or 0)
        out["hourly_cents"]          = int(out.get("hourly_cents") or 0)
        out["estimated_total_cents"] = int(out.get("estimated_total_cents") or out["hourly_cents"])
        out["surge_multiplier"]      = float(out.get("surge_multiplier") or 1.0)
        out["mode_surcharge_pct"]    = float(out.get("mode_surcharge_pct") or 0.0)
        out["scarcity_index"]        = float(out.get("scarcity_index") or 0.0)
        out["supply_count"]          = int(out.get("supply_count") or 0)
        out["demand_count"]          = int(out.get("demand_count") or 0)
        return out

    # Cas 'raw'
    parts = dict((quote.get("parts") or {}))
    base = int(parts.get("base_per_hour_cents") or 0)
    mode_mult = float(parts.get("mode_mult") or 1.0)
    surge_mult = float(parts.get("surge_mult") or 1.0)
    duration_hours = float(parts.get("duration_hours") or 1.0)

    hourly = int(round(base * mode_mult * surge_mult))
    total  = int(quote.get("price_cents") or round(hourly * duration_hours))

    return {
        "subject_id": quote.get("subject_id") or fallback_subject_id,
        "base_hourly_cents": base,
        "surge_multiplier": surge_mult,
        "mode_surcharge_pct": round((mode_mult - 1.0) * 100.0, 2),
        "hourly_cents": hourly,
        "estimated_total_cents": total,
        "scarcity_index": float(parts.get("scarcity_index") or 0.0),
        "supply_count": int(parts.get("supply") or 0),
        "demand_count": int(parts.get("demand") or 0),
    }


def apply_quote_to_booking(db: Session, booking, quote, platform_fee_rate: float = 0.2):
    # >>> Normaliser avant
    q = _normalize_quote_for_apply(quote, fallback_subject_id=getattr(booking, "subject_id", None))

    total = int(quote["estimated_total_cents"])
    hourly = int (quote["hourly_cents"] or 0)
    
    if total <= 0:
        #Securite pour eviter des bookings incoherents
        total = max(hourly, 0)
    
    fee = int(round(total * platform_fee_rate))
    payout = total - fee

    #booking.currency = quote.get("currency", "cad")
    booking.quoted_price_cents = total
    #booking.final_price_cents = total
    booking.booked_hourly_cents = hourly  # <— AJOUT
    #booking.surge_multiplier = quote.get("surge_multiplier")
    booking.platform_fee_cents = fee
    booking.tutor_payout_cents = payout

    # champs optionnels (ne font rien si la colonne n'existe pas dans ton modèle)
    if hasattr(booking, "surge_multiplier"):
        booking.surge_multiplier = q.get("surge_multiplier")
    if hasattr(booking, "mode_surcharge_pct"):
        booking.mode_surcharge_pct = q.get("mode_surcharge_pct")
    if hasattr(booking, "subject_id") and q.get("subject_id"):
        booking.subject_id = q["subject_id"]

    db.add(booking)
    return booking


# --- Paiements (DEV : confirmation auto avec pm_card_visa) ---
def create_payment_intent_dev(db: Session, payload: CreatePaymentIntentIn):
    # ATTENTION: DEV UNIQUEMENT. En prod, tu utiliseras flutter_stripe + PaymentSheet.
    import os, stripe
    stripe.api_key = os.environ.get("STRIPE_SECRET_KEY", "sk_test_xxx") # à mettre en env
    # retrouve la booking
    bk = db.query(Booking).filter(Booking.id == payload.booking_id).first()
    if not bk:
        raise Exception("Booking introuvable")

    intent = stripe.PaymentIntent.create(
        amount=payload.amount_cents,
        currency=payload.currency,
        payment_method="pm_card_visa",  # DEV
        confirm=True                     # DEV
    )
    bk.payment_intent_id = intent.id
    if intent.status == "succeeded":
        from datetime import datetime as dt
        bk.paid_at = dt.utcnow()
    db.commit(); db.refresh(bk)
    return intent

# --- Devices FCM ---
def register_device_token(db: Session, user: User, token: str, platform: str = None):
    exists = db.query(DeviceToken).filter(DeviceToken.token == token).first()
    if exists:
        # met à jour user_id (si réinstall) & platform
        exists.user_id = user.id
        exists.platform = platform
        db.commit(); db.refresh(exists)
        return exists
    row = DeviceToken(user_id=user.id, token=token, platform=platform)
    db.add(row); db.commit(); db.refresh(row)
    return row


# -----------------------------
# Reviews
# -----------------------------
def create_review(db: Session, student_id: int, review: ReviewCreate):
    booking = db.query(Booking).filter(Booking.id == review.booking_id, Booking.student_id == student_id).first()
    if not booking:
        raise Exception("Séance introuvable ou non autorisée")

    from models import Review
    existing_review = db.query(Review).filter(Review.booking_id == review.booking_id).first()
    if existing_review:
        raise Exception("Un avis existe déjà pour cette séance")

    db_review = Review(
        booking_id=review.booking_id,
        student_id=student_id,
        tutor_id=review.tutor_id,
        rating=review.rating,
        comment=review.comment
    )
    db.add(db_review)
    db.commit()
    db.refresh(db_review)
    return db_review

def get_reviews_for_tutor(db: Session, tutor_id: int):
    from models import Review
    return db.query(Review).filter(Review.tutor_id == tutor_id).all()

def get_tutor_average_rating(db: Session, tutor_id: int) -> Optional[float]:
    from models import Review
    reviews = db.query(Review).filter(Review.tutor_id == tutor_id).all()
    if not reviews:
        return None
    avg = sum(r.rating for r in reviews) / len(reviews)
    return round(avg, 2)
