 # Définit les "schemas" de validation et de réponses de l'API (Pydantic)
# schemas.py

from pydantic import BaseModel, EmailStr, ConfigDict, Field, AliasChoices
from typing import List, Optional, Any #gestion des matieres
#import datetime
from datetime import datetime
from datetime import time
from datetime import date
from typing import Literal


#commentaire rajouter le 1er aout pour refaire la fonction matiere
# class UserBase(BaseModel):
#     email: EmailStr
#     is_tutor: bool

# class UserCreate(UserBase):
#     password: str | None = None  # Peut être None pour un compte Google
#     google_id: str | None = None # Ajouté pour l'inscription via Google

# class UserOut(UserBase):
#     id: int
#     is_active: bool
#     google_id: str | None = None

#     model_config = {
#     "from_attributes": True
# }

# schemas.py

# ---------- Auth ----------
class Token(BaseModel):
    access_token: str
    token_type: str

# ---------- Subjects ----------
class SubjectBase(BaseModel):
    name: str

class SubjectCreate(SubjectBase):
    difficulty: int = 1
    demand_window_minutes: int = 60
    # difficulty: int = Field(default=3, ge=1, le=5)
    # demand_window_minutes: int = Field(default=120, ge=15, le=360)
    #pass mis en commentaire le 6 octobre

class SubjectOut(SubjectBase):
    id: int
    difficulty: int
    demand_window_minutes: int
    model_config = ConfigDict(from_attributes=True)


# Estimation prix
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

# ---------- Users ----------
class UserBase(BaseModel):
    email: EmailStr
    is_tutor: bool

# --- Inscription Étudiant (classique) ---
class StudentRegister(BaseModel):
    email: EmailStr
    password: str
    first_name: str
    last_name: str

# --- Inscription Tuteur (classique) ---
class TutorRegister(BaseModel):
    email: EmailStr
    password: str
    subjects: List[int]                  # OBLIGATOIRE pour tuteur
    first_name: str
    last_name: str


class UserCreate(UserBase):
   # supprimer pour eviter des doublons email: EmailStr
    password: Optional[str] = None            # peut être None pour Google
    # Accepte “is_tutor” ou “isTutor”
    is_tutor: bool = Field(validation_alias=AliasChoices("is_tutor", "isTutor"))
    google_id: Optional[str] = None
    subjects: Optional[List[int]] = None      # IDs de matières (côté entrée)
    latitude: Optional[float] = None
    longitude: Optional[float] = None
    first_name: Optional[str] = None
    last_name: Optional[str] = None

class UserOut(UserBase):
    id: int
    is_active: bool
    google_id: Optional[str] = None
    subjects: Optional[List[SubjectOut]] = None  # objets matières (côté sortie)
    latitude: Optional[float] = None
    longitude: Optional[float] = None
    first_name: Optional[str] = None
    last_name: Optional[str] = None
    next_exam_subject: Optional[str] = None     # AJOUT
    next_exam_date: Optional[date] = None       # AJOUT
    service_radius_km: Optional[float] = None   # <-- AJOUT
    is_on_duty: Optional[bool] = None
   # class Config: orm_mode = True

   
    # Pydantic v2 : autorise la validation depuis des attributs d'objets ORM
    model_config = ConfigDict(from_attributes=True)

# ---------- Help Requests ----------
class HelpRequestCreate(BaseModel):
    subject_id: int
    description: Optional[str] = None
    latitude: Optional[float] = None
    longitude: Optional[float] = None
    objective: Optional[str] = None
    duration_min: Optional[int] = None
    budget_cents: Optional[int] = None
    mode: Optional[str] = None  # "online" | "in_person" | "hybrid"

class HelpRequestOut(BaseModel):
    id: int
    student_id: int
    subject: SubjectOut
    description: Optional[str] = None
    created_at: datetime
    latitude: Optional[float] = None
    longitude: Optional[float] = None

    model_config = ConfigDict(from_attributes=True)

# ---------- Availability ----------
class AvailabilityBase(BaseModel):
    day_of_week: int
    start_time: time
    end_time: time
    is_online: Optional[bool] = True
    is_in_person: Optional[bool] = True

class AvailabilityCreate(AvailabilityBase):
    pass

class AvailabilityOut(AvailabilityBase):
    id: int
    tutor_id: int

    model_config = ConfigDict(from_attributes=True)

# ---------- Booking ----------
class BookingCreate(BaseModel):
    tutor_id: int
    availability_id: int
    scheduled_for: datetime

class BookingOut(BaseModel):
    id: int
    student_id: int
    tutor_id: int
    availability_id: int
    scheduled_for: datetime
    status: str

    model_config = ConfigDict(from_attributes=True)

# ---------- Search ----------
class TutorSearchResultOut(BaseModel):
    tutor: UserOut
    distance_km: float
    average_rating: Optional[float] = None

    model_config = ConfigDict(from_attributes=True)


class TutorProfileOut(BaseModel):
    id: int
    first_name: Optional[str] = None
    last_name: Optional[str] = None
    email: EmailStr
    bio: Optional[str] = None
    hourly_rate_cents: Optional[int] = None
    subjects: List[SubjectOut] = []
    average_rating: Optional[float] = None
    reviews_count: int = 0
    model_config = ConfigDict(from_attributes=True)


#Notation - Avis
class ReviewCreate(BaseModel):
    booking_id: int
    tutor_id: int
    rating: int  # 1 à 5
    comment: Optional[str] = None

class ReviewOut(BaseModel):
    id: int
    booking_id: int
    student_id: int
    tutor_id: int
    rating: int
    comment: Optional[str] = None
    created_at: datetime

    model_config = ConfigDict (
    from_attributes = True)

class NextExamUpdate(BaseModel):                 # AJOUT
    subject: str
    date: date

# Matches de demandes pour tuteur

class HelpRequestMatchOut(BaseModel):
    request: HelpRequestOut
    distance_km: Optional[float] = None

    model_config = ConfigDict(from_attributes=True)

class AcceptHelpRequestIn(BaseModel):
    help_request_id: int
    availability_id: int
    scheduled_for: datetime  # ISO 8601

class BookingStatusUpdate(BaseModel):
    action: Literal["confirm", "cancel", "complete"]

class TutorSettingsUpdate(BaseModel):
    service_radius_km: Optional[float] = None

# --- Paiements (dev simplifié) ---
class CreatePaymentIntentIn(BaseModel):
    booking_id: int
    amount_cents: Optional[int] = Field(default=None, ge=50)  # Stripe min ~50
    currency: str = "cad"

class CreatePaymentIntentOut(BaseModel):
    payment_intent_id: str
    status: str

# --- Devices FCM ---
class DeviceTokenIn(BaseModel):
    token: str
    platform: Optional[str] = None

class DeviceTokenOut(BaseModel):
    id: int
    token: str
    platform: Optional[str] = None
    model_config = ConfigDict(from_attributes=True)


#-- les disponibilites du tuteur
class TimeInterval(BaseModel):
    start_time: time
    end_time: time

class DayAvailabilityInput(BaseModel):
    day_of_week: int                    # 0..6 (Lun..Dim)
    intervals: List[TimeInterval]
    is_online: Optional[bool] = True
    is_in_person: Optional[bool] = True

class WeeklyAvailabilityUpdate(BaseModel):
    days: List[DayAvailabilityInput]

class TutorStatusUpdate(BaseModel):
    is_on_duty: bool

