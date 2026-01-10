# models.py pour payments-service
from datetime import datetime, timezone
from . import db
from sqlalchemy import BigInteger, Integer, Text, DateTime, Numeric, CheckConstraint, event


class PaymentIntent(db.Model):
    """Intentions de paiement Stripe"""
    __tablename__ = 'payment_intents'
    
    id = db.Column(BigInteger, primary_key=True, autoincrement=True)
    booking_id = db.Column(BigInteger, nullable=False, index=True)
    
    # Stripe
    stripe_payment_intent_id = db.Column(Text, unique=True, nullable=False)
    stripe_client_secret = db.Column(Text, nullable=False)
    
    # Montant
    amount_cents = db.Column(Integer, nullable=False)
    currency = db.Column(Text, default='cad', nullable=False)
    
    # Statut
    status = db.Column(Text, default='created', nullable=False)
    # Status possibles: created, requires_payment_method, requires_confirmation, 
    #                   requires_action, processing, succeeded, canceled, failed
    
    # Timestamps
    created_at = db.Column(DateTime(timezone=True), nullable=False, server_default=db.func.now())
    updated_at = db.Column(DateTime(timezone=True), nullable=False, server_default=db.func.now())
    
    __table_args__ = (
        CheckConstraint(
            "status IN ('created','requires_payment_method','requires_confirmation','requires_action','processing','succeeded','canceled','failed')",
            name='check_payment_intent_status'
        ),
    )
    
    def to_dict(self):
        return {
            'id': self.id,
            'booking_id': self.booking_id,
            'stripe_payment_intent_id': self.stripe_payment_intent_id,
            'stripe_client_secret': self.stripe_client_secret,
            'amount_cents': self.amount_cents,
            'currency': self.currency,
            'status': self.status,
            'created_at': self.created_at.isoformat() if self.created_at else None,
            'updated_at': self.updated_at.isoformat() if self.updated_at else None,
        }


class InstantSessionPayment(db.Model):
    """Paiements pour les sessions instantanées"""
    __tablename__ = 'instant_session_payments'
    
    id = db.Column(BigInteger, primary_key=True, autoincrement=True)
    help_request_id = db.Column(BigInteger, nullable=False, unique=True, index=True)
    instant_booking_id = db.Column(BigInteger, nullable=True, index=True)
    
    # Utilisateurs
    student_id = db.Column(BigInteger, nullable=False, index=True)
    tutor_id = db.Column(BigInteger, nullable=False, index=True)
    
    # Stripe
    stripe_payment_intent_id = db.Column(Text, unique=True, nullable=True)
    stripe_client_secret = db.Column(Text, nullable=True)
    
    # Montants
    authorized_amount_cents = db.Column(Integer, nullable=True)  # Montant autorisé initialement
    final_amount_cents = db.Column(Integer, nullable=True)       # Montant final capturé
    tutor_payout_cents = db.Column(Integer, nullable=True)
    platform_fee_cents = db.Column(Integer, nullable=True)
    currency = db.Column(Text, default='cad', nullable=False)
    
    # Durée de la session
    duration_seconds = db.Column(Integer, nullable=True)
    rate_per_minute_cents = db.Column(Integer, nullable=True)
    
    # Statut
    status = db.Column(Text, default='pending', nullable=False)
    # Status possibles: pending, authorized, captured, refunded, failed, canceled
    
    # Timestamps
    authorized_at = db.Column(DateTime(timezone=True), nullable=True)
    captured_at = db.Column(DateTime(timezone=True), nullable=True)
    created_at = db.Column(DateTime(timezone=True), nullable=False, server_default=db.func.now())
    updated_at = db.Column(DateTime(timezone=True), nullable=False, server_default=db.func.now())
    
    __table_args__ = (
        CheckConstraint(
            "status IN ('pending','authorized','captured','refunded','failed','canceled')",
            name='check_instant_payment_status'
        ),
    )
    
    def to_dict(self):
        return {
            'id': self.id,
            'help_request_id': self.help_request_id,
            'instant_booking_id': self.instant_booking_id,
            'student_id': self.student_id,
            'tutor_id': self.tutor_id,
            'stripe_payment_intent_id': self.stripe_payment_intent_id,
            'authorized_amount_cents': self.authorized_amount_cents,
            'final_amount_cents': self.final_amount_cents,
            'tutor_payout_cents': self.tutor_payout_cents,
            'platform_fee_cents': self.platform_fee_cents,
            'currency': self.currency,
            'duration_seconds': self.duration_seconds,
            'rate_per_minute_cents': self.rate_per_minute_cents,
            'status': self.status,
            'authorized_at': self.authorized_at.isoformat() if self.authorized_at else None,
            'captured_at': self.captured_at.isoformat() if self.captured_at else None,
            'created_at': self.created_at.isoformat() if self.created_at else None,
            'updated_at': self.updated_at.isoformat() if self.updated_at else None,
        }


class Refund(db.Model):
    """Remboursements"""
    __tablename__ = 'refunds'
    
    id = db.Column(BigInteger, primary_key=True, autoincrement=True)
    payment_intent_id = db.Column(BigInteger, db.ForeignKey('payment_intents.id'), nullable=True)
    instant_payment_id = db.Column(BigInteger, db.ForeignKey('instant_session_payments.id'), nullable=True)
    
    # Stripe
    stripe_refund_id = db.Column(Text, unique=True, nullable=True)
    
    # Montant
    amount_cents = db.Column(Integer, nullable=False)
    currency = db.Column(Text, default='cad', nullable=False)
    reason = db.Column(Text, nullable=True)
    
    # Statut
    status = db.Column(Text, default='pending', nullable=False)
    # Status possibles: pending, succeeded, failed, canceled
    
    # Timestamps
    created_at = db.Column(DateTime(timezone=True), nullable=False, server_default=db.func.now())
    processed_at = db.Column(DateTime(timezone=True), nullable=True)
    
    def to_dict(self):
        return {
            'id': self.id,
            'payment_intent_id': self.payment_intent_id,
            'instant_payment_id': self.instant_payment_id,
            'stripe_refund_id': self.stripe_refund_id,
            'amount_cents': self.amount_cents,
            'currency': self.currency,
            'reason': self.reason,
            'status': self.status,
            'created_at': self.created_at.isoformat() if self.created_at else None,
            'processed_at': self.processed_at.isoformat() if self.processed_at else None,
        }


@event.listens_for(PaymentIntent, 'before_update', propagate=True)
def set_payment_intent_updated_at(mapper, connection, target):
    target.updated_at = datetime.now(timezone.utc)


@event.listens_for(InstantSessionPayment, 'before_update', propagate=True)
def set_instant_payment_updated_at(mapper, connection, target):
    target.updated_at = datetime.now(timezone.utc)
