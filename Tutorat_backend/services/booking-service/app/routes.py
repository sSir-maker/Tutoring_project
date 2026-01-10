from flask import Blueprint, request, jsonify
from datetime import datetime, timezone
from . import db
from .models import InstantBooking

bp = Blueprint('booking', __name__, url_prefix='/booking')

BOOKING_STATUSES = {'authorized', 'in_progress', 'completed', 'captured', 'canceled'}


def _parse_datetime(value, field_name):
    if value is None:
        return None
    if isinstance(value, datetime):
        return value
    if isinstance(value, str):
        try:
            parsed = datetime.fromisoformat(value)
            if parsed.tzinfo is None:
                parsed = parsed.replace(tzinfo=timezone.utc)
            return parsed
        except ValueError:
            raise ValueError(f"{field_name} must be ISO 8601 datetime string")
    raise ValueError(f"{field_name} has invalid type")


def _compute_duration(started_at, ended_at):
    if started_at and ended_at:
        return int((ended_at - started_at).total_seconds())
    return None


@bp.route('/instant-bookings', methods=['GET'])
def list_instant_bookings():
    tutor_id = request.args.get('tutor_id', type=int)
    student_id = request.args.get('student_id', type=int)
    status = request.args.get('status')
    help_request_id = request.args.get('help_request_id', type=int)

    query = InstantBooking.query
    if tutor_id is not None:
        query = query.filter_by(tutor_id=tutor_id)
    if student_id is not None:
        query = query.filter_by(student_id=student_id)
    if help_request_id is not None:
        query = query.filter_by(help_request_id=help_request_id)
    if status is not None:
        query = query.filter_by(status=status)

    bookings = query.order_by(InstantBooking.created_at.desc()).all()
    return jsonify([booking.to_dict() for booking in bookings]), 200


@bp.route('/instant-bookings/<int:booking_id>', methods=['GET'])
def get_instant_booking(booking_id):
    booking = InstantBooking.query.get_or_404(booking_id)
    return jsonify(booking.to_dict()), 200


@bp.route('/instant-bookings', methods=['POST'])
def create_instant_booking():
    data = request.get_json() or {}

    required_fields = ['help_request_id', 'student_id', 'tutor_id']
    missing = [field for field in required_fields if field not in data]
    if missing:
        return jsonify({'error': f"Missing required fields: {', '.join(missing)}"}), 400

    status = data.get('status', 'authorized')
    if status not in BOOKING_STATUSES:
        return jsonify({'error': f"status must be one of {sorted(BOOKING_STATUSES)}"}), 400

    try:
        started_at = _parse_datetime(data.get('started_at'), 'started_at')
        ended_at = _parse_datetime(data.get('ended_at'), 'ended_at')
    except ValueError as err:
        return jsonify({'error': str(err)}), 400

    instant_booking = InstantBooking(
        help_request_id=data['help_request_id'],
        student_id=data['student_id'],
        tutor_id=data['tutor_id'],
        status=status,
        currency=data.get('currency', 'cad'),
        stripe_payment_intent_id=data.get('stripe_payment_intent_id'),
        stripe_client_secret=data.get('stripe_client_secret'),
        started_at=started_at,
        ended_at=ended_at,
        duration_sec=data.get('duration_sec')
    )

    if instant_booking.duration_sec is None:
        instant_booking.duration_sec = _compute_duration(started_at, ended_at)

    db.session.add(instant_booking)
    db.session.commit()

    return jsonify({'id': instant_booking.id, 'message': 'Instant booking created successfully'}), 201


@bp.route('/instant-bookings/<int:booking_id>', methods=['PUT'])
def update_instant_booking(booking_id):
    booking = InstantBooking.query.get_or_404(booking_id)
    data = request.get_json() or {}

    if 'status' in data:
        if data['status'] not in BOOKING_STATUSES:
            return jsonify({'error': f"status must be one of {sorted(BOOKING_STATUSES)}"}), 400
        booking.status = data['status']

    if 'currency' in data:
        booking.currency = data['currency']

    for field in ['stripe_payment_intent_id', 'stripe_client_secret', 'student_id', 'tutor_id']:
        if field in data:
            setattr(booking, field, data[field])

    started_at = booking.started_at
    ended_at = booking.ended_at

    if 'started_at' in data:
        try:
            started_at = _parse_datetime(data['started_at'], 'started_at')
        except ValueError as err:
            return jsonify({'error': str(err)}), 400
        booking.started_at = started_at

    if 'ended_at' in data:
        try:
            ended_at = _parse_datetime(data['ended_at'], 'ended_at')
        except ValueError as err:
            return jsonify({'error': str(err)}), 400
        booking.ended_at = ended_at

    if 'duration_sec' in data:
        booking.duration_sec = data['duration_sec']
    else:
        booking.duration_sec = _compute_duration(started_at, ended_at)

    db.session.commit()
    return jsonify({'message': 'Instant booking updated successfully'}), 200


@bp.route('/instant-bookings/<int:booking_id>', methods=['DELETE'])
def delete_instant_booking(booking_id):
    booking = InstantBooking.query.get_or_404(booking_id)
    db.session.delete(booking)
    db.session.commit()
    return jsonify({'message': 'Instant booking deleted successfully'}), 200

