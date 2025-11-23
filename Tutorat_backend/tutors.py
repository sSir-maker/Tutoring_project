# tutors.py
from fastapi import APIRouter, Depends, HTTPException, Query
from sqlalchemy.orm import Session
from typing import Optional, List, Dict, Any
from datetime import datetime, timezone
import math
from sqlalchemy import or_, and_

from database import SessionLocal
from models import User, HelpRequest
from auth import get_current_user

router = APIRouter(prefix="/tutors/me", tags=["tutors"])


# ------------------------------------------------------------
# DB session
# ------------------------------------------------------------
def get_db():
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()


# ------------------------------------------------------------
# Distance (approx. plane)
# ------------------------------------------------------------
def _distance_km(lat1: Optional[float], lon1: Optional[float],
                 lat2: Optional[float], lon2: Optional[float]) -> Optional[float]:
    if lat1 is None or lon1 is None or lat2 is None or lon2 is None:
        return None
    km_per_deg = 111.32
    dlat = (lat2 - lat1) * km_per_deg
    mean_lat_rad = math.radians((lat1 + lat2) / 2.0)
    dlon = (lon2 - lon1) * km_per_deg * math.cos(mean_lat_rad)
    return (dlat * dlat + dlon * dlon) ** 0.5


# ------------------------------------------------------------
# Matches “Aide express” / demandes ouvertes
# ------------------------------------------------------------
@router.get("/matches")
def get_matches(
    # filtres optionnels
    mode: Optional[str] = Query(None, regex="^(online|in_person|hybrid)$"),

    # distance & inclusion
    max_distance_km: float = Query(20.0, ge=0.0),
    include_without_location: bool = Query(False),

    # tri & pagination
    sort_by: str = Query("distance"),  # "distance" | "created_at"
    order: str = Query("asc"),         # "asc" | "desc"
    page: int = Query(1, ge=1),
    page_size: int = Query(20, ge=1, le=100),

    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """
    Renvoie une liste de demandes compatibles pour le tuteur connecté :

    - Aide express ouvertes : is_instant = True & status = 'searching'
    - Aide express acceptées par MOI : is_instant = True & status = 'accepted' & accepted_tutor_id = me
    - (optionnel) planifiées : is_instant = False & status in ('pending', 'open')

    Compatibilité min : le tuteur enseigne la matière. Tri côté Python, pagination.
    """
    if not current_user or not current_user.is_tutor:
        raise HTTPException(status_code=403, detail="Tuteur requis")

    # Mes matières (compat)
    my_subject_ids = [s.id for s in current_user.subjects]
    if not my_subject_ids:
        return []

    # Exclure mes propres demandes
    q = db.query(HelpRequest).filter(HelpRequest.student_id != current_user.id)

    # Filtre matière
    q = q.filter(HelpRequest.subject_id.in_(my_subject_ids))

    # Filtre mode éventuel
    if mode is not None:
        q = q.filter(HelpRequest.mode == mode)

    # Filtre par statut / instantané
    q = q.filter(
        or_(
            and_(HelpRequest.is_instant == True, HelpRequest.status == 'searching'),
            and_(HelpRequest.is_instant == True,
                 HelpRequest.status == 'accepted',
                 HelpRequest.accepted_tutor_id == current_user.id),
            and_(HelpRequest.is_instant == False,
                 HelpRequest.status.in_(["pending", "open"]))
        )
    )

    rows = q.all()

    # Distance / filtre côté Python
    tutor_has_location = (current_user.latitude is not None and current_user.longitude is not None)
    effective_include_wo_loc = include_without_location or not tutor_has_location

    enriched: List[Dict[str, Any]] = []
    for hr in rows:
        dist = _distance_km(
            current_user.latitude, current_user.longitude,
            getattr(hr, "latitude", None), getattr(hr, "longitude", None)
        )
        if dist is None and not effective_include_wo_loc:
            continue
        if dist is not None and max_distance_km > 0.0 and dist > max_distance_km:
            continue
        enriched.append({"hr": hr, "distance": dist})

    # Tri
    sort_by = (sort_by or "distance").lower()
    order = (order or "asc").lower()
    reverse = (order == "desc")

    if sort_by == "created_at":
        enriched.sort(key=lambda x: (x["hr"].created_at or datetime.min), reverse=reverse)
    else:
        def dist_key(x):
            d = x["distance"]
            if d is None:
                return float('inf') if not reverse else float('-inf')
            return d
        enriched.sort(key=dist_key, reverse=reverse)

    # Pagination
    start = (page - 1) * page_size
    end = start + page_size
    paged = enriched[start:end]

    # Sortie (LISTE) compatible ApiService.getTutorMatches()
    out: List[Dict[str, Any]] = []
    for item in paged:
        hr: HelpRequest = item["hr"]
        dist = item["distance"]
        out.append({
            "request": {
                "id": hr.id,
                "subject_id": hr.subject_id,
                "mode": hr.mode,
                "is_instant": bool(getattr(hr, "is_instant", False)),
                "status": getattr(hr, "status", None),
                "student_id": hr.student_id,
                "tutor_id": getattr(hr, "accepted_tutor_id", None),  # aligné client
                "objective": getattr(hr, "objective", None),
                "subject_name": getattr(hr.subject, "name", None),
                "description": getattr(hr, "description", None),
                "created_at": hr.created_at.isoformat() if hr.created_at else None,
                "lat": getattr(hr, "latitude", None),
                "lng": getattr(hr, "longitude", None),
            },
            "distance_km": dist,
        })
   
    print(f"[matches] tutor={current_user.id} subjects={[s.id for s in current_user.subjects]} -> {len(out)} items")

    return out


# ------------------------------------------------------------
# Acceptation “instantanée” — pas de disponibilité requise
# ------------------------------------------------------------
@router.post("/accept-request")
def accept_request(
    help_request_id: int = Query(..., description="ID de la demande à accepter"),
    db: Session = Depends(get_db),
    current_user: User = Depends(get_current_user),
):
    """
    Accepte une demande instantanée (ou ouverte) :
      - pas de créneau à valider,
      - status = 'accepted',
      - accepted_tutor_id = moi,
      - idempotent si déjà accepté par moi.
    """
    if not current_user or not current_user.is_tutor:
        raise HTTPException(status_code=403, detail="Tuteur requis")

    hr = db.query(HelpRequest).filter(HelpRequest.id == help_request_id).first()
    if not hr:
        raise HTTPException(status_code=404, detail="Demande introuvable")

    # Conflit si autre tuteur l'a déjà
    if hr.status == "accepted" and hr.accepted_tutor_id and hr.accepted_tutor_id != current_user.id:
        raise HTTPException(status_code=409, detail="Déjà acceptée par un autre tuteur")

    # Idempotent si c'est déjà moi
    if hr.status == "accepted" and hr.accepted_tutor_id == current_user.id:
        return {
            "ok": True,
            "help_request_id": hr.id,
            "status": hr.status,
            "accepted_tutor_id": hr.accepted_tutor_id,
        }

    hr.status = "accepted"
    hr.accepted_tutor_id = current_user.id
    if hasattr(hr, "accepted_at"):
        hr.accepted_at = datetime.now(timezone.utc)

    db.add(hr)
    db.commit()
    db.refresh(hr)

    # (Optionnel) notifier l’étudiant ici

    return {
        "ok": True,
        "help_request_id": hr.id,
        "status": hr.status,
        "accepted_tutor_id": hr.accepted_tutor_id,
    }
