# schemas.py pour payments-service
from pydantic import BaseModel, Field
from typing import Optional
from datetime import datetime


# ---------- Payment Intent (réservations classiques) ----------
class CreatePaymentIntentIn(BaseModel):
    booking_id: int
    amount_cents: Optional[int] = Field(default=None, ge=50)  # Stripe min ~50
    currency: str = "cad"


class CreatePaymentIntentOut(BaseModel):
    payment_intent_id: str
    client_secret: str
    status: str


class PaymentIntentOut(BaseModel):
    id: int
    booking_id: int
    stripe_payment_intent_id: str
    amount_cents: int
    currency: str
    status: str
    created_at: Optional[datetime] = None
    updated_at: Optional[datetime] = None


# ---------- Instant Session Payments ----------
class InstantStartIn(BaseModel):
    """Démarrer une session instantanée (autoriser le paiement)"""
    help_request_id: int
    tutor_id: int
    max_duration_minutes: int = 60  # Durée max pour calculer l'autorisation
    currency: str = "cad"


class InstantStartOut(BaseModel):
    payment_id: int
    help_request_id: int
    stripe_payment_intent_id: Optional[str] = None
    client_secret: Optional[str] = None
    authorized_amount_cents: int
    status: str


class InstantCompleteIn(BaseModel):
    """Compléter une session instantanée (capturer le paiement)"""
    help_request_id: int
    duration_seconds: int = Field(ge=0)


class InstantCompleteOut(BaseModel):
    payment_id: int
    help_request_id: int
    final_amount_cents: int
    tutor_payout_cents: int
    platform_fee_cents: int
    duration_seconds: int
    status: str


class InstantPaymentOut(BaseModel):
    id: int
    help_request_id: int
    student_id: int
    tutor_id: int
    authorized_amount_cents: Optional[int] = None
    final_amount_cents: Optional[int] = None
    tutor_payout_cents: Optional[int] = None
    platform_fee_cents: Optional[int] = None
    currency: str = "cad"
    duration_seconds: Optional[int] = None
    status: str
    created_at: Optional[datetime] = None


# ---------- Refund ----------
class RefundIn(BaseModel):
    booking_id: Optional[int] = None
    help_request_id: Optional[int] = None
    amount_cents: Optional[int] = None  # Si None, remboursement total
    reason: Optional[str] = None


class RefundOut(BaseModel):
    id: int
    stripe_refund_id: Optional[str] = None
    amount_cents: int
    currency: str
    reason: Optional[str] = None
    status: str
    created_at: Optional[datetime] = None


# ---------- Webhook ----------
class StripeWebhookEvent(BaseModel):
    """Événement webhook Stripe"""
    type: str
    data: dict
