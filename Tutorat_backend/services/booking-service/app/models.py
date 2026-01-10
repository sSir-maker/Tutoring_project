# models.py pour booking-service
from . import db
from sqlalchemy import (
    BigInteger, Text, Integer, DateTime, Float, Numeric,
    CheckConstraint, UniqueConstraint, event,
)
from datetime import datetime, timezone


class Booking(db.Model):
    """Réservations de sessions de tutorat"""
    __tablename__ = 'bookings'

    id = db.Column(BigInteger, primary_key=True, autoincrement=True)
    student_id = db.Column(BigInteger, nullable=False, index=True)
    tutor_id = db.Column(BigInteger, nullable=False, index=True)
    availability_id = db.Column(BigInteger, nullable=True)  # Peut être null pour les sessions instantanées
    help_request_id = db.Column(BigInteger, nullable=True, index=True)  # Lien vers la demande d'aide
    
    # Planification
    scheduled_for = db.Column(DateTime(timezone=True), nullable=False)
    duration_min = db.Column(Integer, nullable=True)
    
    # Statut
    status = db.Column(Text, nullable=False, default='pending')
    # Status possibles: pending, confirmed, in_progress, completed, canceled
    
    # Tarification
    currency = db.Column(Text, default='cad', nullable=False)
    quoted_price_cents = db.Column(Integer, nullable=True)
    surge_multiplier = db.Column(Float, nullable=True)
    final_price_cents = db.Column(Integer, nullable=True)
    tutor_payout_cents = db.Column(Integer, nullable=True)
    platform_fee_cents = db.Column(Integer, nullable=True)
    booked_hourly_cents = db.Column(Integer, nullable=True)
    
    # Paiement
    payment_intent_id = db.Column(Text, nullable=True)
    paid_at = db.Column(DateTime(timezone=True), nullable=True)
    
    # Timestamps
    created_at = db.Column(DateTime(timezone=True), nullable=False, server_default=db.func.now())
    updated_at = db.Column(DateTime(timezone=True), nullable=False, server_default=db.func.now(), onupdate=db.func.now())

    __table_args__ = (
        CheckConstraint(
            "status IN ('pending','confirmed','in_progress','completed','canceled')",
            name='check_booking_status'
        ),
    )

    def to_dict(self):
        return {
            'id': self.id,
            'student_id': self.student_id,
            'tutor_id': self.tutor_id,
            'availability_id': self.availability_id,
            'help_request_id': self.help_request_id,
            'scheduled_for': self.scheduled_for.isoformat() if self.scheduled_for else None,
            'duration_min': self.duration_min,
            'status': self.status,
            'currency': self.currency,
            'quoted_price_cents': self.quoted_price_cents,
            'surge_multiplier': self.surge_multiplier,
            'final_price_cents': self.final_price_cents,
            'tutor_payout_cents': self.tutor_payout_cents,
            'platform_fee_cents': self.platform_fee_cents,
            'booked_hourly_cents': self.booked_hourly_cents,
            'payment_intent_id': self.payment_intent_id,
            'paid_at': self.paid_at.isoformat() if self.paid_at else None,
            'created_at': self.created_at.isoformat() if self.created_at else None,
            'updated_at': self.updated_at.isoformat() if self.updated_at else None,
        }


class InstantBooking(db.Model):
    """Réservations instantanées (sessions en temps réel)"""
    __tablename__ = 'instant_bookings'

    id = db.Column(BigInteger, primary_key=True, autoincrement=True)
    help_request_id = db.Column(BigInteger, unique=True, nullable=False)
    student_id = db.Column(BigInteger, nullable=False, index=True)
    tutor_id = db.Column(BigInteger, nullable=False, index=True)
    
    # Statut
    status = db.Column(Text, nullable=False, default='authorized')
    # Status possibles: authorized, in_progress, completed, captured, canceled
    
    # Paiement Stripe
    currency = db.Column(Text, nullable=False, default='cad')
    stripe_payment_intent_id = db.Column(Text, nullable=True)
    stripe_client_secret = db.Column(Text, nullable=True)
    
    # Durée de la session
    started_at = db.Column(DateTime(timezone=True), nullable=True)
    ended_at = db.Column(DateTime(timezone=True), nullable=True)
    duration_sec = db.Column(Integer, nullable=True)
    
    # Montants
    amount_cents = db.Column(Integer, nullable=True)
    tutor_payout_cents = db.Column(Integer, nullable=True)
    platform_fee_cents = db.Column(Integer, nullable=True)
    
    # Timestamps
    created_at = db.Column(DateTime(timezone=True), nullable=False, server_default=db.func.now())
    updated_at = db.Column(DateTime(timezone=True), nullable=False, server_default=db.func.now(), onupdate=db.func.now())

    __table_args__ = (
        UniqueConstraint('help_request_id', name='uniq_instant_booking_help_request'),
        CheckConstraint(
            "status IN ('authorized','in_progress','completed','captured','canceled')",
            name='check_instant_booking_status'
        ),
    )

    def to_dict(self):
        return {
            'id': self.id,
            'help_request_id': self.help_request_id,
            'student_id': self.student_id,
            'tutor_id': self.tutor_id,
            'status': self.status,
            'currency': self.currency,
            'stripe_payment_intent_id': self.stripe_payment_intent_id,
            'stripe_client_secret': self.stripe_client_secret,
            'started_at': self.started_at.isoformat() if self.started_at else None,
            'ended_at': self.ended_at.isoformat() if self.ended_at else None,
            'duration_sec': self.duration_sec,
            'amount_cents': self.amount_cents,
            'tutor_payout_cents': self.tutor_payout_cents,
            'platform_fee_cents': self.platform_fee_cents,
            'created_at': self.created_at.isoformat() if self.created_at else None,
            'updated_at': self.updated_at.isoformat() if self.updated_at else None,
        }


@event.listens_for(Booking, 'before_update', propagate=True)
def set_booking_updated_at(mapper, connection, target):
    target.updated_at = datetime.now(timezone.utc)


@event.listens_for(InstantBooking, 'before_update', propagate=True)
def set_instant_booking_updated_at(mapper, connection, target):
    target.updated_at = datetime.now(timezone.utc)
