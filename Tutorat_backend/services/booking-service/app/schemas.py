# schemas.py pour booking-service
from pydantic import BaseModel, ConfigDict, Field
from typing import Optional, Literal
from datetime import datetime


# ---------- Booking ----------
class BookingCreate(BaseModel):
    tutor_id: int
    availability_id: Optional[int] = None  # Optionnel pour les sessions instantanées
    scheduled_for: datetime
    help_request_id: Optional[int] = None
    duration_min: Optional[int] = None
    quoted_price_cents: Optional[int] = None


class BookingOut(BaseModel):
    id: int
    student_id: int
    tutor_id: int
    availability_id: Optional[int] = None
    help_request_id: Optional[int] = None
    scheduled_for: datetime
    duration_min: Optional[int] = None
    status: str
    currency: str = "cad"
    quoted_price_cents: Optional[int] = None
    surge_multiplier: Optional[float] = None
    final_price_cents: Optional[int] = None
    tutor_payout_cents: Optional[int] = None
    platform_fee_cents: Optional[int] = None
    booked_hourly_cents: Optional[int] = None
    payment_intent_id: Optional[str] = None
    paid_at: Optional[datetime] = None
    created_at: Optional[datetime] = None
    updated_at: Optional[datetime] = None
    model_config = ConfigDict(from_attributes=True)


# ---------- Booking Status Update ----------
class BookingStatusUpdate(BaseModel):
    action: Literal["confirm", "cancel", "complete", "start"]


# ---------- Instant Booking ----------
class InstantBookingCreate(BaseModel):
    help_request_id: int
    tutor_id: int
    currency: str = "cad"


class InstantBookingOut(BaseModel):
    id: int
    help_request_id: int
    student_id: int
    tutor_id: int
    status: str
    currency: str = "cad"
    stripe_payment_intent_id: Optional[str] = None
    stripe_client_secret: Optional[str] = None
    started_at: Optional[datetime] = None
    ended_at: Optional[datetime] = None
    duration_sec: Optional[int] = None
    amount_cents: Optional[int] = None
    tutor_payout_cents: Optional[int] = None
    platform_fee_cents: Optional[int] = None
    created_at: Optional[datetime] = None
    updated_at: Optional[datetime] = None
    model_config = ConfigDict(from_attributes=True)


class InstantBookingComplete(BaseModel):
    """Compléter une session instantanée"""
    duration_seconds: int = Field(ge=0)


# ---------- Session Actions ----------
class StartSessionIn(BaseModel):
    booking_id: int


class EndSessionIn(BaseModel):
    booking_id: int
    duration_seconds: int = Field(ge=0)
