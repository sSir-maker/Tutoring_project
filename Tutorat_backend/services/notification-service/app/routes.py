from flask import Blueprint, request, jsonify
from . import db
from .models import Notification

bp = Blueprint('notification', __name__, url_prefix='/notification')

@bp.route('/', methods=['GET'])
def get_notifications():
    user_id = request.args.get('user_id', type=int)
    if user_id:
        notifications = Notification.query.filter_by(user_id=user_id).all()
    else:
        notifications = Notification.query.all()
    
    return jsonify([{
        'id': n.id,
        'user_id': n.user_id,
        'title': n.title,
        'message': n.message,
        'read': n.read,
        'created_at': n.created_at.isoformat() if n.created_at else None
    } for n in notifications]), 200

@bp.route('/', methods=['POST'])
def create_notification():
    data = request.get_json()
    
    notification = Notification(
        user_id=data['user_id'],
        title=data['title'],
        message=data['message']
    )
    
    db.session.add(notification)
    db.session.commit()
    
    return jsonify({
        'id': notification.id,
        'message': 'Notification created successfully'
    }), 201

@bp.route('/<int:notification_id>/read', methods=['PUT'])
def mark_as_read(notification_id):
    notification = Notification.query.get_or_404(notification_id)
    notification.read = True
    db.session.commit()
    
    return jsonify({'message': 'Notification marked as read'}), 200

@bp.route('/send', methods=['POST'])
def send_notification():
    """Envoie une notification à plusieurs utilisateurs (pour FCM)"""
    data = request.get_json() or {}
    user_ids = data.get('user_ids', [])
    title = data.get('title', '')
    body = data.get('body', '')
    notification_data = data.get('data', {})
    
    if not user_ids or not title or not body:
        return jsonify({'error': 'user_ids, title, body are required'}), 400
    
    # Créer une notification pour chaque utilisateur
    notifications = []
    for user_id in user_ids:
        notification = Notification(
            user_id=user_id,
            title=title,
            message=body
        )
        db.session.add(notification)
        notifications.append(notification)
    
    db.session.commit()
    
    # TODO: Envoyer via FCM si disponible
    # Pour l'instant, on crée juste les notifications en DB
    
    return jsonify({
        'message': f'Notifications sent to {len(notifications)} users',
        'count': len(notifications)
    }), 200

