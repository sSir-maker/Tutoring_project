# schemas.py pour matching-service
from pydantic import BaseModel, ConfigDict, Field
from typing import Optional, List
from datetime import datetime


# ---------- Subject (référence) ----------
class SubjectOut(BaseModel):
    id: int
    name: str
    difficulty: int = 1
    demand_window_minutes: int = 60
    model_config = ConfigDict(from_attributes=True)


# ---------- User (référence) ----------
class UserOut(BaseModel):
    id: int
    email: str
    is_tutor: bool
    is_active: bool = True
    first_name: Optional[str] = None
    last_name: Optional[str] = None
    latitude: Optional[float] = None
    longitude: Optional[float] = None
    service_radius_km: Optional[float] = None
    is_on_duty: Optional[bool] = None
    hourly_rate_cents: Optional[int] = None
    model_config = ConfigDict(from_attributes=True)


# ---------- Help Requests ----------
class HelpRequestCreate(BaseModel):
    subject_id: int
    description: Optional[str] = None
    latitude: Optional[float] = None
    longitude: Optional[float] = None
    objective: Optional[str] = None  # "Aide express", "Entraide", etc.
    duration_min: Optional[int] = None
    budget_cents: Optional[int] = None
    mode: Optional[str] = None  # "online" | "in_person" | "hybrid"
    is_instant: bool = False


class HelpRequestOut(BaseModel):
    id: int
    student_id: int
    subject_id: int
    subject: Optional[SubjectOut] = None
    description: Optional[str] = None
    objective: Optional[str] = None
    mode: Optional[str] = None
    latitude: Optional[float] = None
    longitude: Optional[float] = None
    duration_min: Optional[int] = None
    budget_cents: Optional[int] = None
    is_instant: bool = False
    status: str = "pending"
    accepted_tutor_id: Optional[int] = None
    accepted_at: Optional[datetime] = None
    created_at: datetime
    expires_at: Optional[datetime] = None
    model_config = ConfigDict(from_attributes=True)


# ---------- Help Request Matches ----------
class HelpRequestMatchOut(BaseModel):
    id: int
    help_request_id: int
    tutor_id: int
    distance_km: Optional[float] = None
    skill_score: Optional[float] = None
    global_score: Optional[float] = None
    status: str = "notified"
    notified_at: Optional[datetime] = None
    decision_at: Optional[datetime] = None
    model_config = ConfigDict(from_attributes=True)


class HelpRequestWithMatchOut(BaseModel):
    """Demande d'aide avec distance pour un tuteur"""
    request: HelpRequestOut
    distance_km: Optional[float] = None
    model_config = ConfigDict(from_attributes=True)


# ---------- Accept Help Request ----------
class AcceptHelpRequestIn(BaseModel):
    help_request_id: int
    availability_id: Optional[int] = None  # Optionnel pour les demandes instantanées
    scheduled_for: Optional[datetime] = None  # ISO 8601, optionnel pour instantané


class AcceptInstantHelpRequestIn(BaseModel):
    """Acceptation d'une demande instantanée"""
    help_request_id: int


# ---------- Tutor Search ----------
class TutorSearchParams(BaseModel):
    subject_id: Optional[int] = None
    latitude: Optional[float] = None
    longitude: Optional[float] = None
    max_distance_km: Optional[float] = 50.0
    mode: Optional[str] = None  # "online" | "in_person" | "hybrid"


class TutorSearchResultOut(BaseModel):
    tutor: UserOut
    distance_km: float
    average_rating: Optional[float] = None
    subjects: List[SubjectOut] = []
    model_config = ConfigDict(from_attributes=True)


# ---------- Price Estimate ----------
class PriceEstimateRequest(BaseModel):
    subject_id: int
    duration_min: int = 60
    mode: Optional[str] = None  # "online" | "in_person" | "hybrid"


class PriceEstimateOut(BaseModel):
    subject_id: int
    base_hourly_cents: int
    surge_multiplier: float
    mode_surcharge_pct: int
    hourly_cents: int
    estimated_total_cents: int
    scarcity_index: float
    supply_count: int
    demand_count: int
    currency: str = "cad"
