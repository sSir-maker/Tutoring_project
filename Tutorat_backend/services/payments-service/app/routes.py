from flask import Blueprint, request, jsonify
import os
import stripe
from datetime import datetime, timezone
from . import db
from .models import PaymentIntent
from .service_client import ServiceClient

bp = Blueprint('payments', __name__, url_prefix='/payments')

STRIPE_SECRET_KEY = os.environ.get('STRIPE_SECRET_KEY')
PAYMENTS_ENABLED = bool(STRIPE_SECRET_KEY)

if PAYMENTS_ENABLED:
    stripe.api_key = STRIPE_SECRET_KEY


@bp.route('/create-intent', methods=['POST'])
def create_intent():
    """Crée un PaymentIntent pour une réservation"""
    if not PAYMENTS_ENABLED:
        return jsonify({'error': 'Paiements désactivés (STRIPE_SECRET_KEY manquant)'}), 503
    
    data = request.get_json() or {}
    booking_id = data.get('booking_id')
    
    if not booking_id:
        return jsonify({'error': 'booking_id est requis'}), 400
    
    # Vérifier que le booking existe via booking-service
    booking = ServiceClient.get_booking(booking_id)
    if not booking:
        return jsonify({'error': 'Réservation introuvable'}), 404
    
    # amount_cents devrait être calculé ou fourni
    amount_cents = data.get('amount_cents')
    if not amount_cents or amount_cents <= 0:
        # Utiliser le montant du booking si disponible
        amount_cents = booking.get('quoted_price_cents') or booking.get('final_price_cents')
        if not amount_cents or amount_cents <= 0:
            return jsonify({'error': 'Montant invalide (amount_cents requis)'}), 400
    
    currency = data.get('currency', 'cad')
    
    try:
        intent = stripe.PaymentIntent.create(
            amount=amount_cents,
            currency=currency,
            automatic_payment_methods={"enabled": True},
            metadata={"booking_id": str(booking_id)}
        )
        
        payment_intent = PaymentIntent(
            booking_id=booking_id,
            stripe_payment_intent_id=intent.id,
            stripe_client_secret=intent.client_secret,
            amount_cents=amount_cents,
            currency=currency,
            status='created'
        )
        db.session.add(payment_intent)
        db.session.commit()
        
        return jsonify({
            'client_secret': intent.client_secret,
            'payment_intent_id': intent.id,
            'amount_cents': amount_cents,
            'currency': currency
        }), 200
        
    except stripe.error.StripeError as e:
        return jsonify({'error': f'Erreur Stripe: {str(e)}'}), 400


@bp.route('/webhook', methods=['POST'])
def stripe_webhook():
    """Webhook Stripe pour les événements de paiement"""
    if not PAYMENTS_ENABLED:
        return jsonify({'error': 'Paiements désactivés'}), 503
    
    payload = request.get_data()
    sig = request.headers.get('stripe-signature')
    endpoint_secret = os.environ.get('STRIPE_WEBHOOK_SECRET')
    
    if not endpoint_secret:
        return jsonify({'error': 'Webhook non configuré'}), 503
    
    try:
        event = stripe.Webhook.construct_event(payload, sig, endpoint_secret)
    except stripe.error.SignatureVerificationError:
        return jsonify({'error': 'Signature Stripe invalide'}), 400
    
    event_type = event['type']
    data = event['data']['object']
    
    if event_type == 'payment_intent.succeeded':
        booking_id = int((data.get('metadata') or {}).get('booking_id', '0'))
        intent_id = data['id']
        
        payment_intent = PaymentIntent.query.filter_by(
            stripe_payment_intent_id=intent_id
        ).first()
        
        if payment_intent:
            payment_intent.status = 'succeeded'
            payment_intent.updated_at = datetime.now(timezone.utc)
            db.session.commit()
        
        # Notifier le booking-service que le paiement a réussi
        ServiceClient.update_booking_status(booking_id, 'completed')
    
    elif event_type == 'payment_intent.payment_failed':
        intent_id = data['id']
        payment_intent = PaymentIntent.query.filter_by(
            stripe_payment_intent_id=intent_id
        ).first()
        
        if payment_intent:
            payment_intent.status = 'failed'
            payment_intent.updated_at = datetime.now(timezone.utc)
            db.session.commit()
    
    return jsonify({'ok': True}), 200


@bp.route('/refund', methods=['POST'])
def refund_booking():
    """Rembourse une réservation"""
    if not PAYMENTS_ENABLED:
        return jsonify({'error': 'Paiements désactivés'}), 503
    
    data = request.get_json() or {}
    booking_id = data.get('booking_id')
    
    if not booking_id:
        return jsonify({'error': 'booking_id est requis'}), 400
    
    payment_intent = PaymentIntent.query.filter_by(booking_id=booking_id).first()
    if not payment_intent or not payment_intent.stripe_payment_intent_id:
        return jsonify({'error': 'PaymentIntent introuvable pour cette réservation'}), 404
    
    try:
        refund = stripe.Refund.create(payment_intent=payment_intent.stripe_payment_intent_id)
        payment_intent.status = 'canceled'
        payment_intent.updated_at = datetime.now(timezone.utc)
        db.session.commit()
        
        return jsonify({
            'status': 'refunded',
            'refund_id': refund.id
        }), 200
        
    except stripe.error.StripeError as e:
        return jsonify({'error': f'Erreur remboursement: {str(e)}'}), 400


@bp.route('/instant-start', methods=['POST'])
def instant_start():
    """Démarre une séance instantanée (autorisation avec capture manuelle)"""
    if not PAYMENTS_ENABLED:
        return jsonify({'error': 'Paiements désactivés'}), 503
    
    data = request.get_json() or {}
    help_request_id = data.get('help_request_id')
    tutor_id = data.get('tutor_id')
    currency = data.get('currency', 'cad')
    
    if not help_request_id or not tutor_id:
        return jsonify({'error': 'help_request_id et tutor_id sont requis'}), 400
    
    # Récupérer l'estimation du prix depuis matching-service
    estimate = ServiceClient.get_price_estimate(help_request_id)
    amount_cents = data.get('amount_cents')
    
    if not amount_cents or amount_cents <= 0:
        if estimate:
            amount_cents = estimate.get('estimated_total_cents', 0)
        else:
            # Fallback: estimation basique
            amount_cents = 3000  # 30.00 CAD par défaut
    
    if amount_cents <= 0:
        return jsonify({'error': 'Montant invalide'}), 400
    
    try:
        intent = stripe.PaymentIntent.create(
            amount=int(amount_cents),
            currency=currency,
            capture_method='manual',  # Autorisation avec capture manuelle
            automatic_payment_methods={"enabled": True},
            metadata={
                "booking_id": str(data.get('booking_id', '')),
                "help_request_id": str(help_request_id),
                "tutor_id": str(tutor_id),
                "student_id": str(data.get('student_id', '')),
            },
        )
        
        payment_intent = PaymentIntent(
            booking_id=data.get('booking_id'),
            stripe_payment_intent_id=intent.id,
            stripe_client_secret=intent.client_secret,
            amount_cents=amount_cents,
            currency=currency,
            status='created'
        )
        db.session.add(payment_intent)
        db.session.commit()
        
        return jsonify({
            'client_secret': intent.client_secret,
            'booking_id': data.get('booking_id'),
            'payment_intent_id': intent.id
        }), 200
        
    except stripe.error.StripeError as e:
        msg = getattr(e, 'user_message', None) or str(e)
        return jsonify({'error': f'Stripe: {msg}'}), 400


@bp.route('/instant-complete', methods=['POST'])
def instant_complete():
    """Termine et capture une séance instantanée"""
    if not PAYMENTS_ENABLED:
        return jsonify({'error': 'Paiements désactivés'}), 503
    
    data = request.get_json() or {}
    booking_id = data.get('booking_id')
    duration_seconds = data.get('duration_seconds')
    
    if not booking_id:
        return jsonify({'error': 'booking_id est requis'}), 400
    
    if not duration_seconds or duration_seconds <= 0:
        return jsonify({'error': 'duration_seconds est requis et doit être > 0'}), 400
    
    payment_intent = PaymentIntent.query.filter_by(booking_id=booking_id).first()
    if not payment_intent or not payment_intent.stripe_payment_intent_id:
        return jsonify({'error': 'PaymentIntent introuvable pour cette réservation'}), 404
    
    # Récupérer le booking pour obtenir le tarif horaire
    booking = ServiceClient.get_booking(booking_id)
    hourly_cents = booking.get('booked_hourly_cents') or payment_intent.amount_cents
    
    # Calculer le montant final basé sur la durée réelle
    duration_seconds = data.get('duration_seconds', 0)
    minutes = max(int((duration_seconds + 59) // 60), 15)  # Minimum 15 minutes
    final_amount_cents = int(round(hourly_cents * (minutes / 60.0)))
    
    # Utiliser le montant fourni si présent
    if 'final_amount_cents' in data:
        final_amount_cents = data['final_amount_cents']
    
    try:
        stripe.PaymentIntent.capture(
            payment_intent.stripe_payment_intent_id,
            amount_to_capture=final_amount_cents
        )
        
        payment_intent.status = 'succeeded'
        payment_intent.updated_at = datetime.now(timezone.utc)
        db.session.commit()
        
        return jsonify({
            'status': 'captured',
            'final_price_cents': final_amount_cents
        }), 200
        
    except stripe.error.StripeError as e:
        msg = getattr(e, 'user_message', None) or str(e)
        return jsonify({'error': f'Stripe capture: {msg}'}), 400


@bp.route('/payment-intents/<int:payment_intent_id>', methods=['GET'])
def get_payment_intent(payment_intent_id):
    """Récupère un PaymentIntent par ID"""
    payment_intent = PaymentIntent.query.get_or_404(payment_intent_id)
    return jsonify(payment_intent.to_dict()), 200


@bp.route('/payment-intents', methods=['GET'])
def list_payment_intents():
    """Liste les PaymentIntents (avec filtres optionnels)"""
    booking_id = request.args.get('booking_id', type=int)
    status = request.args.get('status')
    
    query = PaymentIntent.query
    if booking_id is not None:
        query = query.filter_by(booking_id=booking_id)
    if status is not None:
        query = query.filter_by(status=status)
    
    payment_intents = query.order_by(PaymentIntent.created_at.desc()).all()
    return jsonify([pi.to_dict() for pi in payment_intents]), 200

