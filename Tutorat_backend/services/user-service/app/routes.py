from flask import Blueprint, request, jsonify
from sqlalchemy import func
from . import db
from .models import User, Device, Availability
from datetime import datetime, timezone
from .service_client import ServiceClient

bp = Blueprint('users', __name__, url_prefix='/users')

# Routes pour les utilisateurs
@bp.route('/', methods=['GET'])
def get_users():
    """Récupérer la liste des utilisateurs avec filtres optionnels"""
    is_tutor = request.args.get('is_tutor', type=bool)
    is_on_duty = request.args.get('is_on_duty', type=bool)
    google_id = request.args.get('google_id')
    
    query = User.query
    if is_tutor is not None:
        query = query.filter_by(is_tutor=is_tutor)
    if is_on_duty is not None:
        query = query.filter_by(is_on_duty=is_on_duty)
    if google_id:
        query = query.filter_by(google_id=google_id)
    
    users = query.all()
    return jsonify([user.to_dict() for user in users]), 200

@bp.route('/<int:user_id>', methods=['GET'])
def get_user(user_id):
    """Récupérer un utilisateur par son ID"""
    user = User.query.get(user_id)
    if user:
        return jsonify(user.to_dict()), 200
    return jsonify({'error': 'User not found'}), 404

@bp.route('/by-email/<email>', methods=['GET'])
def get_user_by_email(email):
    """Récupérer un utilisateur par son email"""
    user = User.query.filter_by(email=email).first()
    if user:
        return jsonify(user.to_dict()), 200
    return jsonify({'error': 'User not found'}), 404

@bp.route('/', methods=['POST'])
def create_user():
    """Créer un nouvel utilisateur"""
    data = request.get_json()
    
    # Vérifier si l'email existe déjà
    if User.query.filter_by(email=data['email']).first():
        return jsonify({'error': 'Email already exists'}), 400
    
    user = User(
        email=data['email'],
        hashed_password=data.get('hashed_password'),  # Peut être None pour Google OAuth
        first_name=data.get('first_name'),
        last_name=data.get('last_name'),
        phone=data.get('phone'),
        is_tutor=data.get('is_tutor', False),
        is_active=data.get('is_active', True),
        is_on_duty=data.get('is_on_duty', False),
        latitude=data.get('latitude'),
        longitude=data.get('longitude'),
        google_id=data.get('google_id'),  # Pour OAuth Google
        service_radius_km=data.get('service_radius_km', 20.0),  # Rayon de service par défaut
        rating_count=0,
        rating_avg=0.0
    )
    
    db.session.add(user)
    db.session.commit()
    
    return jsonify({
        'id': user.id,
        'message': 'User created successfully'
    }), 201

@bp.route('/<int:user_id>', methods=['PUT'])
def update_user(user_id):
    """Mettre à jour un utilisateur"""
    user = User.query.get_or_404(user_id)
    data = request.get_json()
    
    if 'email' in data:
        # Vérifier si le nouvel email existe déjà (sauf pour cet utilisateur)
        existing_user = User.query.filter_by(email=data['email']).first()
        if existing_user and existing_user.id != user_id:
            return jsonify({'error': 'Email already exists'}), 400
        user.email = data['email']
    
    if 'hashed_password' in data:
        user.hashed_password = data['hashed_password']
    if 'first_name' in data:
        user.first_name = data['first_name']
    if 'last_name' in data:
        user.last_name = data['last_name']
    if 'phone' in data:
        user.phone = data['phone']
    if 'is_tutor' in data:
        user.is_tutor = data['is_tutor']
    if 'is_on_duty' in data:
        user.is_on_duty = data['is_on_duty']
    if 'rating_avg' in data:
        user.rating_avg = data['rating_avg']
    if 'rating_count' in data:
        user.rating_count = data['rating_count']
    if 'latitude' in data:
        user.latitude = data['latitude']
    if 'longitude' in data:
        user.longitude = data['longitude']
    
    # updated_at sera mis à jour automatiquement par onupdate
    db.session.commit()
    
    return jsonify({'message': 'User updated successfully'}), 200


# ----- Profile endpoints (pour /me/profile) -----
@bp.route('/<int:user_id>/profile', methods=['PUT'])
def update_profile(user_id):
    """Mettre à jour le profil (first_name, last_name)"""
    user = User.query.get_or_404(user_id)
    data = request.get_json() or {}
    
    if 'first_name' in data:
        user.first_name = data['first_name']
    if 'last_name' in data:
        user.last_name = data['last_name']
    
    db.session.commit()
    
    return jsonify(user.to_dict()), 200


# ----- Location endpoints (pour /me/location) -----
@bp.route('/<int:user_id>/location', methods=['PUT'])
def update_location(user_id):
    """Mettre à jour la localisation"""
    user = User.query.get_or_404(user_id)
    data = request.get_json() or {}
    
    if 'latitude' in data:
        user.latitude = data['latitude']
    if 'longitude' in data:
        user.longitude = data['longitude']
    
    db.session.commit()
    
    return jsonify(user.to_dict()), 200


# ----- Tutor Settings endpoints (pour /tutors/me/settings) -----
@bp.route('/<int:user_id>/tutor-settings', methods=['PUT'])
def update_tutor_settings(user_id):
    """Mettre à jour les paramètres tuteur (service_radius_km)"""
    user = User.query.get_or_404(user_id)
    
    if not user.is_tutor:
        return jsonify({'error': 'Réservé aux tuteurs'}), 403
    
    data = request.get_json() or {}
    
    if 'service_radius_km' in data:
        user.service_radius_km = data['service_radius_km']
    
    db.session.commit()
    
    return jsonify(user.to_dict()), 200


# ----- Tutor Status endpoints (pour /tutors/me/status) -----
@bp.route('/<int:user_id>/tutor-status', methods=['PUT'])
def update_tutor_status(user_id):
    """Mettre à jour le statut on_duty du tuteur"""
    user = User.query.get_or_404(user_id)
    
    if not user.is_tutor:
        return jsonify({'error': 'Réservé aux tuteurs'}), 403
    
    data = request.get_json() or {}
    
    if 'is_on_duty' in data:
        user.is_on_duty = bool(data['is_on_duty'])
    
    db.session.commit()
    
    return jsonify(user.to_dict()), 200

@bp.route('/<int:user_id>', methods=['DELETE'])
def delete_user(user_id):
    """Supprimer un utilisateur"""
    user = User.query.get_or_404(user_id)
    db.session.delete(user)
    db.session.commit()
    
    return jsonify({'message': 'User deleted successfully'}), 200

# Routes pour les devices (FCM) - Compatible avec /me/devices
@bp.route('/<int:user_id>/devices', methods=['GET'])
def get_user_devices(user_id):
    """Récupérer tous les devices d'un utilisateur"""
    devices = Device.query.filter_by(user_id=user_id).all()
    return jsonify([device.to_dict() for device in devices]), 200

@bp.route('/<int:user_id>/devices', methods=['POST'])
def register_device(user_id):
    """Enregistrer un nouveau device pour un utilisateur"""
    # Vérifier que l'utilisateur existe
    user = User.query.get_or_404(user_id)
    
    data = request.get_json()
    
    # Vérifier si le device existe déjà pour cet utilisateur
    existing_device = Device.query.filter_by(
        user_id=user_id,
        token=data['token']
    ).first()
    
    if existing_device:
        # Mettre à jour last_seen_at
        existing_device.last_seen_at = datetime.now(timezone.utc)
        existing_device.platform = data.get('platform', existing_device.platform)
        db.session.commit()
        return jsonify({
            'id': existing_device.id,
            'message': 'Device updated successfully'
        }), 200
    
    device = Device(
        user_id=user_id,
        token=data['token'],
        platform=data.get('platform')
    )
    
    db.session.add(device)
    db.session.commit()
    
    return jsonify({
        'id': device.id,
        'message': 'Device registered successfully'
    }), 201

@bp.route('/devices/<int:device_id>', methods=['PUT'])
def update_device(device_id):
    """Mettre à jour un device"""
    device = Device.query.get_or_404(device_id)
    data = request.get_json()
    
    if 'token' in data:
        # Vérifier l'unicité du token pour cet utilisateur
        existing = Device.query.filter_by(
            user_id=device.user_id,
            token=data['token']
        ).first()
        if existing and existing.id != device_id:
            return jsonify({'error': 'Token already exists for this user'}), 400
        device.token = data['token']
    
    if 'platform' in data:
        device.platform = data['platform']
    
    device.last_seen_at = datetime.now(timezone.utc)
    db.session.commit()
    
    return jsonify({'message': 'Device updated successfully'}), 200

@bp.route('/devices/<int:device_id>', methods=['DELETE'])
def delete_device(device_id):
    """Supprimer un device"""
    device = Device.query.get_or_404(device_id)
    db.session.delete(device)
    db.session.commit()
    
    return jsonify({'message': 'Device deleted successfully'}), 200


# ----- Tutor Profile -----
@bp.route('/tutors/<int:tutor_id>/profile', methods=['GET'])
def get_tutor_profile(tutor_id):
    """Récupère le profil public d'un tuteur"""
    user = User.query.filter_by(id=tutor_id, is_tutor=True).first_or_404()
    
    # Récupérer les matières depuis subject-service
    subjects = ServiceClient.get_tutor_subjects(tutor_id)
    
    # Récupérer les notes depuis review-service
    reviews = ServiceClient.get_tutor_reviews(tutor_id)
    
    return jsonify({
        'id': user.id,
        'first_name': user.first_name,
        'last_name': user.last_name,
        'email': user.email,
        'bio': getattr(user, 'bio', None),
        'hourly_rate_cents': getattr(user, 'hourly_rate_cents', None),
        'subjects': subjects,
        'average_rating': reviews.get('average_rating') or (float(user.rating_avg) if user.rating_avg else None),
        'reviews_count': reviews.get('reviews_count') or (user.rating_count or 0),
    }), 200


# ----- Tutor Availabilities -----
@bp.route('/tutors/<int:tutor_id>/availabilities', methods=['GET'])
def get_tutor_availabilities(tutor_id):
    """Récupère les disponibilités d'un tuteur"""
    user = User.query.filter_by(id=tutor_id, is_tutor=True).first_or_404()
    
    availabilities = Availability.query.filter_by(tutor_id=tutor_id).all()
    return jsonify([av.to_dict() for av in availabilities]), 200


@bp.route('/tutors/<int:tutor_id>/availabilities', methods=['POST'])
def add_tutor_availability(tutor_id):
    """Ajoute une disponibilité pour un tuteur"""
    user = User.query.filter_by(id=tutor_id, is_tutor=True).first_or_404()
    data = request.get_json() or {}
    
    required_fields = ['day_of_week', 'start_time', 'end_time']
    missing = [field for field in required_fields if field not in data]
    if missing:
        return jsonify({'error': f"Missing required fields: {', '.join(missing)}"}), 400
    
    from datetime import time as dtime
    
    # Parser les heures
    start_time = data['start_time']
    end_time = data['end_time']
    if isinstance(start_time, str):
        parts = start_time.split(':')
        start_time = dtime(int(parts[0]), int(parts[1]) if len(parts) > 1 else 0)
    if isinstance(end_time, str):
        parts = end_time.split(':')
        end_time = dtime(int(parts[0]), int(parts[1]) if len(parts) > 1 else 0)
    
    availability = Availability(
        tutor_id=tutor_id,
        day_of_week=data['day_of_week'],
        start_time=start_time,
        end_time=end_time,
        is_online=data.get('is_online', True),
        is_in_person=data.get('is_in_person', True)
    )
    
    db.session.add(availability)
    db.session.commit()
    
    return jsonify(availability.to_dict()), 201


# ----- Weekly Availability (batch update) -----
@bp.route('/<int:user_id>/weekly-availability', methods=['PUT'])
def update_weekly_availability(user_id):
    """Met à jour les disponibilités hebdomadaires d'un tuteur"""
    user = User.query.filter_by(id=user_id, is_tutor=True).first_or_404()
    data = request.get_json() or {}
    
    days = data.get('days', [])
    
    # Supprimer les anciennes disponibilités
    Availability.query.filter_by(tutor_id=user_id).delete()
    
    from datetime import time as dtime
    
    # Créer les nouvelles disponibilités
    new_availabilities = []
    for day_data in days:
        day_of_week = day_data.get('day_of_week')
        intervals = day_data.get('intervals', [])
        is_online = day_data.get('is_online', True)
        is_in_person = day_data.get('is_in_person', True)
        
        for interval in intervals:
            start_time = interval.get('start_time')
            end_time = interval.get('end_time')
            
            # Parser les heures
            if isinstance(start_time, str):
                parts = start_time.split(':')
                start_time = dtime(int(parts[0]), int(parts[1]) if len(parts) > 1 else 0)
            if isinstance(end_time, str):
                parts = end_time.split(':')
                end_time = dtime(int(parts[0]), int(parts[1]) if len(parts) > 1 else 0)
            
            availability = Availability(
                tutor_id=user_id,
                day_of_week=day_of_week,
                start_time=start_time,
                end_time=end_time,
                is_online=is_online,
                is_in_person=is_in_person
            )
            db.session.add(availability)
            new_availabilities.append(availability)
    
    db.session.commit()
    
    return jsonify([av.to_dict() for av in new_availabilities]), 200


# ----- Next Exam (pour étudiants) -----
@bp.route('/<int:user_id>/next-exam', methods=['PUT'])
def update_next_exam(user_id):
    """Met à jour le prochain examen de l'utilisateur"""
    user = User.query.get_or_404(user_id)
    data = request.get_json() or {}
    
    from datetime import date as ddate
    
    if 'subject' in data:
        user.next_exam_subject = data['subject']
    
    if 'date' in data:
        date_value = data['date']
        if isinstance(date_value, str):
            try:
                # Format attendu: "YYYY-MM-DD"
                user.next_exam_date = ddate.fromisoformat(date_value)
            except ValueError:
                return jsonify({'error': 'date must be in YYYY-MM-DD format'}), 400
        else:
            user.next_exam_date = date_value
    
    db.session.commit()
    
    return jsonify(user.to_dict()), 200


# ----- Tutor Bio & Hourly Rate -----
@bp.route('/<int:user_id>/tutor-profile', methods=['PUT'])
def update_tutor_profile(user_id):
    """Met à jour le profil tuteur (bio, tarif horaire)"""
    user = User.query.filter_by(id=user_id, is_tutor=True).first_or_404()
    data = request.get_json() or {}
    
    if 'bio' in data:
        user.bio = data['bio']
    if 'hourly_rate_cents' in data:
        user.hourly_rate_cents = data['hourly_rate_cents']
    if 'service_radius_km' in data:
        user.service_radius_km = data['service_radius_km']
    
    db.session.commit()
    
    return jsonify(user.to_dict()), 200