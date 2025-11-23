# instant.py
from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel
from typing import Optional, Literal
from datetime import datetime, timezone
from sqlalchemy.orm import Session

from database import SessionLocal
from models import User, HelpRequest, Subject, tutor_subject_association, DeviceToken
from auth import get_current_user

instant_router = APIRouter(prefix="/instant", tags=["instant"])

# ----------------------- DB session -----------------------
def get_db():
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()

# ----------------------- Pydantic I/O -----------------------
class InstantHelpRequestIn(BaseModel):
    subject_id: int
    mode: Literal['online', 'in_person', 'hybrid'] = 'online'
    objective: Optional[str] = 'Aide express'
    duration_min: Optional[int] = None
    budget_cents: Optional[int] = None

    # Deux styles acceptés → on mappe vers les colonnes réelles
    description: Optional[str] = None
    note: Optional[str] = None

    latitude: Optional[float] = None
    longitude: Optional[float] = None
    lat: Optional[float] = None
    lng: Optional[float] = None


# ----------------------- FCM stub -----------------------
def _notify_new_help_request(db: Session, hr: HelpRequest):
    """
    Notifie (stub) des tuteurs on_duty ayant la matière demandée.
    Remplace les prints par ton vrai sender FCM si dispo.
    """
    q = (
        db.query(User)
          .join(tutor_subject_association, User.id == tutor_subject_association.c.tutor_id)
          .filter(tutor_subject_association.c.subject_id == hr.subject_id)
          .filter(User.is_tutor == True, User.is_on_duty == True)
    )
    tutors = q.limit(50).all()
    if not tutors:
        return

    tutor_ids = [t.id for t in tutors]
    tokens = db.query(DeviceToken).filter(DeviceToken.user_id.in_(tutor_ids)).all()

    for dt in tokens:
        print(f"[FCM] would notify user {dt.user_id} token={dt.token} new_help_request id={hr.id}")


# =======================================================
# POST /instant/help-requests  → création aide express
# =======================================================
@instant_router.post("/help-requests", status_code=201)
def create_instant_help_request(
    payload: InstantHelpRequestIn,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """
    Crée une Aide Express.
    - Marque is_instant=True, status='searching'
    - Mappe correctement description/latitude/longitude
    - Retourne {id}
    """
    if not current_user or current_user.is_tutor:
        raise HTTPException(status_code=403, detail="Étudiant requis")

    # Vérif matière (facultatif mais utile)
    sub = db.query(Subject).filter(Subject.id == payload.subject_id).first()
    if not sub:
        raise HTTPException(status_code=404, detail="Matière introuvable")

    desc = payload.description if payload.description is not None else payload.note
    lat = payload.latitude if payload.latitude is not None else payload.lat
    lng = payload.longitude if payload.longitude is not None else payload.lng

    hr = HelpRequest(
        student_id=current_user.id,
        subject_id=payload.subject_id,
        mode=payload.mode,
        created_at=datetime.now(timezone.utc),

        # Champs “instantané” (COLONNES réelles)
        is_instant=True,
        status="searching",

        # Champs business optionnels
        objective=payload.objective,
        duration_min=payload.duration_min,
        budget_cents=payload.budget_cents,

        # Localisation/description
        description=desc,
        latitude=float(lat) if lat is not None else None,
        longitude=float(lng) if lng is not None else None,
    )

    db.add(hr)
    db.commit()
    db.refresh(hr)

    # Notifier (stub)
    try:
        _notify_new_help_request(db, hr)
    except Exception as e:
        print(f"[WARN] FCM notify failed: {e}")

    return {"id": hr.id}


# =======================================================
# POST /instant/help-requests/{id}/accept  → tuteur accepte
# (wrapper pratique si ton front l’utilise)
# =======================================================
@instant_router.post("/help-requests/{help_request_id}/accept")
def accept_instant_help_request(
    help_request_id: int,
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """
    Tuteur accepte une Aide Express:
    - status = 'accepted'
    - accepted_tutor_id = current_user.id
    - accepted_at = maintenant
    - idempotent si déjà accepté par le même tuteur
    """
    if not current_user or not current_user.is_tutor:
        raise HTTPException(status_code=403, detail="Tuteur requis")

    hr = db.query(HelpRequest).filter(HelpRequest.id == help_request_id).first()
    if not hr:
        raise HTTPException(status_code=404, detail="Demande introuvable")

    if not hr.is_instant:
        raise HTTPException(status_code=400, detail="Demande non instantanée")

    # Conflit si accepté par un autre tuteur
    if hr.status == "accepted" and hr.accepted_tutor_id and hr.accepted_tutor_id != current_user.id:
        raise HTTPException(status_code=409, detail="Déjà acceptée par un autre tuteur")

    # Idempotence si c'est déjà moi
    if hr.status == "accepted" and hr.accepted_tutor_id == current_user.id:
        return {
            "ok": True,
            "help_request_id": hr.id,
            "status": hr.status,
            "accepted_tutor_id": hr.accepted_tutor_id,
            "is_instant": hr.is_instant,
        }

    hr.status = "accepted"
    hr.accepted_tutor_id = current_user.id
    hr.accepted_at = datetime.now(timezone.utc)

    db.add(hr)
    db.commit()
    db.refresh(hr)

    print(f"[INFO] Instant accepted by tutor {current_user.id} for help_request {hr.id}")

# 🔔 Broadcast serveur (ceinture + bretelles)
    try:
        # room = hr.id en string
        import asyncio
        payload = {"type": "tutor_joined", "tutor_id": current_user.id}
        loop = None
        try:
            loop = asyncio.get_running_loop()
        except RuntimeError:
            loop = None
        if loop and loop.is_running():
            loop.create_task(ws_manager.broadcast(str(hr.id), payload))
        else:
            asyncio.run(ws_manager.broadcast(str(hr.id), payload))
    except Exception as e:
        print(f"[WS] broadcast tutor_joined failed: {e}")

    return {
        "ok": True,
        "help_request_id": hr.id,
        "status": hr.status,
        "accepted_tutor_id": hr.accepted_tutor_id,
        "is_instant": hr.is_instant,
    }
