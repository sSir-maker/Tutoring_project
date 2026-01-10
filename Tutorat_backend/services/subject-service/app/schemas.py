# schemas.py pour subject-service
from pydantic import BaseModel, ConfigDict, Field
from typing import Optional, List


# ---------- Subjects ----------
class SubjectBase(BaseModel):
    name: str


class SubjectCreate(SubjectBase):
    difficulty: int = Field(default=1, ge=1, le=5)
    demand_window_minutes: int = Field(default=60, ge=15, le=360)
    level: Optional[str] = None


class SubjectUpdate(BaseModel):
    name: Optional[str] = None
    difficulty: Optional[int] = Field(default=None, ge=1, le=5)
    demand_window_minutes: Optional[int] = Field(default=None, ge=15, le=360)
    level: Optional[str] = None
    is_active: Optional[bool] = None


class SubjectOut(SubjectBase):
    id: int
    difficulty: int
    demand_window_minutes: int
    level: Optional[str] = None
    is_active: bool = True
    model_config = ConfigDict(from_attributes=True)


# ---------- Tutor Subject (association) ----------
class TutorSubjectCreate(BaseModel):
    subject_id: int
    proficiency: int = Field(default=3, ge=1, le=5)
    price_per_min: Optional[float] = None


class TutorSubjectUpdate(BaseModel):
    proficiency: Optional[int] = Field(default=None, ge=1, le=5)
    price_per_min: Optional[float] = None
    is_active: Optional[bool] = None


class TutorSubjectOut(BaseModel):
    id: int
    tutor_id: int
    subject_id: int
    proficiency: int
    price_per_min: Optional[float] = None
    is_active: bool = True
    subject: Optional[SubjectOut] = None
    model_config = ConfigDict(from_attributes=True)


# ---------- Batch operations ----------
class TutorSubjectsUpdate(BaseModel):
    """Mise à jour batch des matières d'un tuteur"""
    subject_ids: List[int]  # Liste des IDs de matières à assigner


# ---------- Price Estimate ----------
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
