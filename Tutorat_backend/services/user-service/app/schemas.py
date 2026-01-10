# schemas.py pour user-service
from pydantic import BaseModel, EmailStr, ConfigDict, Field, AliasChoices
from typing import Optional, List
from datetime import date, time


# ---------- Subject (référence pour les réponses) ----------
class SubjectOut(BaseModel):
    id: int
    name: str
    difficulty: int = 1
    demand_window_minutes: int = 60
    model_config = ConfigDict(from_attributes=True)


# ---------- Users ----------
class UserBase(BaseModel):
    email: EmailStr
    is_tutor: bool


class UserCreate(UserBase):
    password: Optional[str] = None  # peut être None pour Google
    is_tutor: bool = Field(validation_alias=AliasChoices("is_tutor", "isTutor"))
    google_id: Optional[str] = None
    subjects: Optional[List[int]] = None  # IDs de matières (côté entrée)
    latitude: Optional[float] = None
    longitude: Optional[float] = None
    first_name: Optional[str] = None
    last_name: Optional[str] = None


class UserOut(UserBase):
    id: int
    is_active: bool = True
    google_id: Optional[str] = None
    subjects: Optional[List[SubjectOut]] = None  # objets matières (côté sortie)
    latitude: Optional[float] = None
    longitude: Optional[float] = None
    first_name: Optional[str] = None
    last_name: Optional[str] = None
    bio: Optional[str] = None
    hourly_rate_cents: Optional[int] = None
    next_exam_subject: Optional[str] = None
    next_exam_date: Optional[date] = None
    service_radius_km: Optional[float] = None
    is_on_duty: Optional[bool] = None
    rating_avg: Optional[float] = None
    rating_count: int = 0
    model_config = ConfigDict(from_attributes=True)


# ---------- Tutor Profile (public) ----------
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
    latitude: Optional[float] = None
    longitude: Optional[float] = None
    service_radius_km: Optional[float] = None
    is_on_duty: Optional[bool] = None
    model_config = ConfigDict(from_attributes=True)


# ---------- Tutor Search Result ----------
class TutorSearchResultOut(BaseModel):
    tutor: UserOut
    distance_km: float
    average_rating: Optional[float] = None
    model_config = ConfigDict(from_attributes=True)


# ---------- Availability ----------
class AvailabilityBase(BaseModel):
    day_of_week: int  # 0 = Lundi ... 6 = Dimanche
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


# ---------- Weekly Availability (batch update) ----------
class TimeInterval(BaseModel):
    start_time: time
    end_time: time


class DayAvailabilityInput(BaseModel):
    day_of_week: int  # 0..6 (Lun..Dim)
    intervals: List[TimeInterval]
    is_online: Optional[bool] = True
    is_in_person: Optional[bool] = True


class WeeklyAvailabilityUpdate(BaseModel):
    days: List[DayAvailabilityInput]


# ---------- Updates ----------
class NextExamUpdate(BaseModel):
    subject: str
    date: date


class TutorSettingsUpdate(BaseModel):
    service_radius_km: Optional[float] = None
    hourly_rate_cents: Optional[int] = None
    bio: Optional[str] = None


class TutorStatusUpdate(BaseModel):
    is_on_duty: bool


# ---------- Device Token ----------
class DeviceTokenIn(BaseModel):
    token: str
    platform: Optional[str] = None  # "ios" | "android" | "web"


class DeviceTokenOut(BaseModel):
    id: int
    token: str
    platform: Optional[str] = None
    model_config = ConfigDict(from_attributes=True)
