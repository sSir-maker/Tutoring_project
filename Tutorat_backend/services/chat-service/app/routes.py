from flask import Blueprint, request, jsonify
from datetime import datetime, timezone
from . import db
from .models import Message

bp = Blueprint('chat', __name__, url_prefix='/chat')

MESSAGE_TYPES = {
    'text',
    'image',
    'webrtc_offer',
    'webrtc_answer',
    'webrtc_ice',
    'typing',
    'system',
}


def _parse_content(value):
    if value is None:
        raise ValueError('content is required')
    if isinstance(value, (dict, list, str, int, float, bool)):
        return value
    raise ValueError('content must be a JSON-serialisable value')


def _parse_datetime(value, field_name):
    if value is None:
        return None
    if isinstance(value, datetime):
        return value if value.tzinfo else value.replace(tzinfo=timezone.utc)
    if isinstance(value, str):
        try:
            parsed = datetime.fromisoformat(value)
            if parsed.tzinfo is None:
                parsed = parsed.replace(tzinfo=timezone.utc)
            return parsed
        except ValueError as exc:
            raise ValueError(f"{field_name} must be ISO 8601 datetime string") from exc
    raise ValueError(f"{field_name} has invalid type")


def _resolve_room(help_request_id, booking_id=None, explicit_room=None):
    if explicit_room:
        return explicit_room
    if booking_id:
        return f"booking:{booking_id}"
    return f"help_request:{help_request_id}"


@bp.route('/messages', methods=['GET'])
def list_messages():
    help_request_id = request.args.get('help_request_id', type=int)
    booking_id = request.args.get('booking_id', type=int)
    sender_id = request.args.get('sender_id', type=int)
    msg_type = request.args.get('msg_type')
    since = request.args.get('since')

    query = Message.query
    if help_request_id is not None:
        query = query.filter_by(help_request_id=help_request_id)
    if booking_id is not None:
        query = query.filter_by(booking_id=booking_id)
    if sender_id is not None:
        query = query.filter_by(sender_id=sender_id)
    if msg_type is not None:
        query = query.filter_by(msg_type=msg_type)

    if since is not None:
        try:
            since_dt = _parse_datetime(since, 'since')
        except ValueError as err:
            return jsonify({'error': str(err)}), 400
        query = query.filter(Message.created_at >= since_dt)

    messages = query.order_by(Message.created_at.asc()).all()
    return jsonify([message.to_dict() for message in messages]), 200


@bp.route('/messages/<int:message_id>', methods=['GET'])
def get_message(message_id):
    message = Message.query.get_or_404(message_id)
    return jsonify(message.to_dict()), 200


@bp.route('/messages', methods=['POST'])
def create_message():
    data = request.get_json() or {}

    required_fields = ['help_request_id', 'sender_id', 'msg_type', 'content']
    missing = [field for field in required_fields if field not in data]
    if missing:
        return jsonify({'error': f"Missing required fields: {', '.join(missing)}"}), 400

    if data['msg_type'] not in MESSAGE_TYPES:
        return jsonify({'error': f"msg_type must be one of {sorted(MESSAGE_TYPES)}"}), 400

    try:
        content = _parse_content(data['content'])
    except ValueError as err:
        return jsonify({'error': str(err)}), 400

    message = Message(
        help_request_id=data['help_request_id'],
        booking_id=data.get('booking_id'),
        sender_id=data['sender_id'],
        msg_type=data['msg_type'],
        content=content,
    )

    if 'created_at' in data:
        try:
            message.created_at = _parse_datetime(data['created_at'], 'created_at')
        except ValueError as err:
            return jsonify({'error': str(err)}), 400

    db.session.add(message)
    db.session.commit()

    # Note: La diffusion en temps réel est gérée par WebSocket via websocket_routes.py
    # Les clients WebSocket connectés recevront les messages via le ConnectionManager

    return jsonify({'id': message.id, 'message': 'Message created successfully'}), 201


@bp.route('/messages/<int:message_id>', methods=['PUT'])
def update_message(message_id):
    message = Message.query.get_or_404(message_id)
    data = request.get_json() or {}

    if 'msg_type' in data:
        if data['msg_type'] not in MESSAGE_TYPES:
            return jsonify({'error': f"msg_type must be one of {sorted(MESSAGE_TYPES)}"}), 400
        message.msg_type = data['msg_type']

    if 'content' in data:
        try:
            message.content = _parse_content(data['content'])
        except ValueError as err:
            return jsonify({'error': str(err)}), 400

    for field in ['help_request_id', 'booking_id', 'sender_id']:
        if field in data:
            setattr(message, field, data[field])

    if 'created_at' in data:
        try:
            message.created_at = _parse_datetime(data['created_at'], 'created_at')
        except ValueError as err:
            return jsonify({'error': str(err)}), 400

    db.session.commit()

    # Note: La diffusion en temps réel est gérée par WebSocket via websocket_routes.py

    return jsonify({'message': 'Message updated successfully'}), 200


@bp.route('/messages/<int:message_id>', methods=['DELETE'])
def delete_message(message_id):
    message = Message.query.get_or_404(message_id)
    db.session.delete(message)
    db.session.commit()

    # Note: La diffusion en temps réel est gérée par WebSocket via websocket_routes.py

    return jsonify({'message': 'Message deleted successfully'}), 200

