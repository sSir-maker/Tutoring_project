# payments.py
import os
import stripe
from fastapi import APIRouter, Depends, HTTPException, status
from pydantic import BaseModel
from sqlalchemy.orm import Session
from datetime import datetime

from fastapi import Request

from database import SessionLocal
import crud, models

router = APIRouter(prefix="/payments", tags=["payments"])

STRIPE_SECRET_KEY = os.getenv("STRIPE_SECRET_KEY")
PAYMENTS_ENABLED = bool(STRIPE_SECRET_KEY)

if PAYMENTS_ENABLED:
    stripe.api_key = STRIPE_SECRET_KEY


def get_db():
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()


class CreateIntentIn(BaseModel):
    booking_id: int


@router.post("/create-intent")
def create_intent(body: CreateIntentIn, db: Session = Depends(get_db)):
    if not PAYMENTS_ENABLED:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Paiements désactivés (STRIPE_SECRET_KEY manquant)"
        )

    booking = db.query(models.Booking).filter(models.Booking.id == body.booking_id).first()
    if not booking:
        raise HTTPException(status_code=404, detail="Réservation introuvable")

    amount_cents = crud.compute_booking_amount_cents(db, booking)
    if amount_cents <= 0:
        raise HTTPException(status_code=400, detail="Montant invalide")

    intent = stripe.PaymentIntent.create(
        amount=amount_cents,
        currency="cad",
        automatic_payment_methods={"enabled": True},
        metadata={"booking_id": str(booking.id)}
    )

    booking.payment_intent_id = intent["id"]
    db.commit()

    return {
        "client_secret": intent["client_secret"],
        "payment_intent_id": intent["id"],
        "amount_cents": amount_cents,
        "currency": "cad"
    }


@router.post("/webhook")
async def stripe_webhook(request: Request):
    payload = await request.body()
    sig = request.headers.get("stripe-signature")
    endpoint_secret = os.getenv("STRIPE_WEBHOOK_SECRET")
    if not endpoint_secret:
        raise HTTPException(status_code=503, detail="Webhook non configuré")

    try:
        event = stripe.Webhook.construct_event(payload, sig, endpoint_secret)
    except stripe.error.SignatureVerificationError:
        raise HTTPException(status_code=400, detail="Signature Stripe invalide")

    et = event["type"]
    data = event["data"]["object"]

    if et == "payment_intent.succeeded":
        booking_id = int((data.get("metadata") or {}).get("booking_id", "0"))
        amount_received = int(data.get("amount_received") or data.get("amount") or 0)
        intent_id = data["id"]

        with SessionLocal() as db:
            b = db.query(models.Booking).get(booking_id)
            if b:
                b.status = "confirmed"
                b.paid_at = datetime.utcnow()
                b.payment_intent_id = intent_id
                db.commit()

    elif et == "payment_intent.payment_failed":
        pass

    return {"ok": True}


class RefundIn(BaseModel):
    booking_id: int


@router.post("/refund")
def refund_booking(body: RefundIn, db: Session = Depends(get_db)):
    if not PAYMENTS_ENABLED:
        raise HTTPException(status_code=503, detail="Paiements désactivés")
    b = db.query(models.Booking).get(body.booking_id)
    if not b or not b.payment_intent_id:
        raise HTTPException(status_code=404, detail="Booking/PI introuvable")

    refund = stripe.Refund.create(payment_intent=b.payment_intent_id)
    b.status = "cancelled"
    db.commit()
    return {"status": "refunded", "refund_id": refund["id"]}


# ---------- INSTANT SESSION (autorisation immédiate + capture manuelle) ----------

class InstantStartIn(BaseModel):
    help_request_id: int
    tutor_id: int
    currency: str = "cad"


@router.post("/instant-start")
def instant_start(body: InstantStartIn, db: Session = Depends(get_db)):
    if not PAYMENTS_ENABLED:
        raise HTTPException(status_code=503, detail="Paiements désactivés")

    hr = db.query(models.HelpRequest).get(body.help_request_id)
    if not hr:
        raise HTTPException(status_code=404, detail="Demande introuvable")

    tutor = db.query(models.User).get(body.tutor_id)
    if not tutor or not tutor.is_tutor:
        raise HTTPException(status_code=404, detail="Tuteur introuvable")

    # Estimation basée sur la matière/durée/mode + position (si fournie)
    lat = hr.latitude if hr.latitude is not None else 45.5017
    lon = hr.longitude if hr.longitude is not None else -73.5673
    duration_min = max(int(hr.duration_min or 60), 15)

    est = crud.estimate_price_cents(
        db=db,
        subject_id=hr.subject_id,
        latitude=lat,
        longitude=lon,
        duration_min=duration_min,
        mode=hr.mode or "online",
        desired_day_of_week=None,
        desired_start_time=None,
        desired_end_time=None,
        alpha=0.5,
    )
    # Normalisation (hourly & total)
    parts = (est or {}).get("parts", {}) or {}
    base_per_hour_cents = int(parts.get("base_per_hour_cents") or 0)
    mode_mult = float(parts.get("mode_mult") or 1.0)
    surge_mult = float(parts.get("surge_mult") or 1.0)
    duration_hours = float(parts.get("duration_hours") or max(0.25, duration_min / 60.0))

    hourly_cents = int(round(base_per_hour_cents * mode_mult * surge_mult))
    estimated_total_cents = int(est.get("price_cents") or round(hourly_cents * duration_hours))
    if estimated_total_cents <= 0:
        estimated_total_cents = max(hourly_cents, 1500)

    # Création d'un booking "instantané"
    b = models.Booking(
        student_id=hr.student_id,
        tutor_id=tutor.id,
        availability_id=None,
        scheduled_for=datetime.utcnow(),
        status="confirmed",
        subject_id=hr.subject_id,
        quoted_price_cents=estimated_total_cents,
        booked_hourly_cents=hourly_cents,
        final_price_cents=None,
    )
    db.add(b)
    db.commit(); db.refresh(b)

    # Crée le PaymentIntent en capture manuelle (autorisation)
    try:
        intent = stripe.PaymentIntent.create(
            amount=int(estimated_total_cents),
            currency=body.currency,
            capture_method="manual",
            automatic_payment_methods={"enabled": True},
            metadata={
                "booking_id": str(b.id),
                "help_request_id": str(hr.id),
                "tutor_id": str(tutor.id),
                "student_id": str(hr.student_id),
            },
        )
    except stripe.error.StripeError as e:
        msg = getattr(e, "user_message", None) or str(e)
        raise HTTPException(status_code=400, detail=f"Stripe: {msg}")

    b.payment_intent_id = intent.id
    db.add(b); db.commit()

    return {"client_secret": intent.client_secret, "booking_id": b.id}


class InstantCompleteIn(BaseModel):
    booking_id: int
    duration_seconds: int


@router.post("/instant-complete")
def instant_complete(body: InstantCompleteIn, db: Session = Depends(get_db)):
    if not PAYMENTS_ENABLED:
        raise HTTPException(status_code=503, detail="Paiements désactivés")

    b = db.query(models.Booking).get(body.booking_id)
    if not b or not b.payment_intent_id:
        raise HTTPException(status_code=404, detail="Booking/PI introuvable")

    hourly = int(b.booked_hourly_cents or b.quoted_price_cents or 0)
    if hourly <= 0:
        raise HTTPException(status_code=400, detail="Tarif horaire invalide")

    # total final = arrondi à la minute (min 15 min)
    minutes = max(int((body.duration_seconds + 59) // 60), 15)
    new_total = int(round(hourly * (minutes / 60.0)))

    # capture finale (peut être égale à l'autorisation si identique)
    try:
        stripe.PaymentIntent.capture(
            b.payment_intent_id,
            amount_to_capture=new_total
        )
    except stripe.error.StripeError as e:
        msg = getattr(e, "user_message", None) or str(e)
        raise HTTPException(status_code=400, detail=f"Stripe capture: {msg}")

    # MAJ booking
    fee = int(round(new_total * 0.2))
    payout = new_total - fee
    b.final_price_cents = new_total
    b.platform_fee_cents = fee
    b.tutor_payout_cents = payout
    b.status = "completed"
    b.paid_at = datetime.utcnow()
    db.add(b); db.commit(); db.refresh(b)

    return {"status": "captured", "final_price_cents": new_total}
