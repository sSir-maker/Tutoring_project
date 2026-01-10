from flask import Blueprint, request, jsonify
from datetime import datetime, timezone, timedelta
from . import db
from .models import HelpRequest, HelpRequestMatch
from .service_client import ServiceClient

bp = Blueprint('matching', __name__, url_prefix='/matching')
instant_bp = Blueprint('instant', __name__, url_prefix='/instant')
pricing_bp = Blueprint('pricing', __name__, url_prefix='/pricing')

HELP_REQUEST_STATUSES = {'pending', 'searching', 'notified', 'matched', 'accepted', 'active', 'completed', 'canceled', 'expired'}
HELP_REQUEST_MODES = {'online', 'in_person', 'hybrid'}
MATCH_STATUSES = {'notified', 'accepted', 'declined', 'timeout'}


# ----- Help Requests -----
@bp.route('/help-requests', methods=['GET'])
def list_help_requests():
    student_id = request.args.get('student_id', type=int)
    status = request.args.get('status')
    subject_id = request.args.get('subject_id', type=int)

    query = HelpRequest.query
    if student_id is not None:
        query = query.filter_by(student_id=student_id)
    if subject_id is not None:
        query = query.filter_by(subject_id=subject_id)
    if status is not None:
        query = query.filter_by(status=status)

    help_requests = query.order_by(HelpRequest.created_at.desc()).all()
    return jsonify([hr.to_dict(include_matches=False) for hr in help_requests]), 200


@bp.route('/help-requests/<int:help_request_id>', methods=['GET'])
def get_help_request(help_request_id):
    help_request = HelpRequest.query.get_or_404(help_request_id)
    include_matches = request.args.get('include_matches', 'false').lower() == 'true'
    return jsonify(help_request.to_dict(include_matches=include_matches)), 200


@bp.route('/help-requests', methods=['POST'])
def create_help_request():
    data = request.get_json() or {}

    if 'student_id' not in data or 'subject_id' not in data:
        return jsonify({'error': 'student_id and subject_id are required'}), 400

    if 'mode' in data and data['mode'] not in HELP_REQUEST_MODES:
        return jsonify({'error': f"mode must be one of {sorted(HELP_REQUEST_MODES)}"}), 400

    if 'status' in data and data['status'] not in HELP_REQUEST_STATUSES:
        return jsonify({'error': f"status must be one of {sorted(HELP_REQUEST_STATUSES)}"}), 400

    help_request = HelpRequest(
        student_id=data['student_id'],
        subject_id=data['subject_id'],
        objective=data.get('objective'),
        mode=data.get('mode'),
        latitude=data.get('latitude'),
        longitude=data.get('longitude'),
        status=data.get('status', 'pending'),
        expires_at=data.get('expires_at')
    )

    if isinstance(help_request.expires_at, str):
        try:
            help_request.expires_at = datetime.fromisoformat(help_request.expires_at)
        except ValueError:
            return jsonify({'error': 'expires_at must be ISO format'}), 400

    db.session.add(help_request)
    db.session.commit()

    return jsonify({'id': help_request.id, 'message': 'Help request created successfully'}), 201


@bp.route('/help-requests/<int:help_request_id>', methods=['PUT'])
def update_help_request(help_request_id):
    help_request = HelpRequest.query.get_or_404(help_request_id)
    data = request.get_json() or {}

    if 'mode' in data:
        if data['mode'] not in HELP_REQUEST_MODES:
            return jsonify({'error': f"mode must be one of {sorted(HELP_REQUEST_MODES)}"}), 400
        help_request.mode = data['mode']

    if 'status' in data:
        if data['status'] not in HELP_REQUEST_STATUSES:
            return jsonify({'error': f"status must be one of {sorted(HELP_REQUEST_STATUSES)}"}), 400
        help_request.status = data['status']

    for field in ['objective', 'latitude', 'longitude', 'subject_id']:
        if field in data:
            setattr(help_request, field, data[field])

    if 'expires_at' in data:
        expires_value = data['expires_at']
        if expires_value is None:
            help_request.expires_at = None
        elif isinstance(expires_value, str):
            try:
                help_request.expires_at = datetime.fromisoformat(expires_value)
            except ValueError:
                return jsonify({'error': 'expires_at must be ISO format'}), 400
        else:
            help_request.expires_at = expires_value

    db.session.commit()
    return jsonify({'message': 'Help request updated successfully'}), 200


@bp.route('/help-requests/<int:help_request_id>', methods=['DELETE'])
def delete_help_request(help_request_id):
    help_request = HelpRequest.query.get_or_404(help_request_id)
    db.session.delete(help_request)
    db.session.commit()
    return jsonify({'message': 'Help request deleted successfully'}), 200


# ----- Help Request Matches -----
@bp.route('/help-requests/<int:help_request_id>/matches', methods=['GET'])
def list_help_request_matches(help_request_id):
    HelpRequest.query.get_or_404(help_request_id)
    status = request.args.get('status')

    query = HelpRequestMatch.query.filter_by(help_request_id=help_request_id)
    if status is not None:
        query = query.filter_by(status=status)

    matches = query.order_by(HelpRequestMatch.id.desc()).all()
    return jsonify([match.to_dict() for match in matches]), 200


@bp.route('/help-requests/<int:help_request_id>/matches', methods=['POST'])
def create_help_request_match(help_request_id):
    HelpRequest.query.get_or_404(help_request_id)
    data = request.get_json() or {}

    if 'tutor_id' not in data:
        return jsonify({'error': 'tutor_id is required'}), 400

    if 'status' in data and data['status'] not in MATCH_STATUSES:
        return jsonify({'error': f"status must be one of {sorted(MATCH_STATUSES)}"}), 400

    match = HelpRequestMatch(
        help_request_id=help_request_id,
        tutor_id=data['tutor_id'],
        distance_km=data.get('distance_km'),
        skill_score=data.get('skill_score'),
        global_score=data.get('global_score'),
        status=data.get('status', 'notified'),
        notified_at=data.get('notified_at'),
        decision_at=data.get('decision_at')
    )

    for field in ['notified_at', 'decision_at']:
        value = getattr(match, field)
        if isinstance(value, str):
            try:
                setattr(match, field, datetime.fromisoformat(value))
            except ValueError:
                return jsonify({'error': f'{field} must be ISO format'}), 400

    db.session.add(match)
    db.session.commit()

    return jsonify({'id': match.id, 'message': 'Help request match created successfully'}), 201


@bp.route('/matches/<int:match_id>', methods=['GET'])
def get_match(match_id):
    match = HelpRequestMatch.query.get_or_404(match_id)
    return jsonify(match.to_dict()), 200


@bp.route('/matches/<int:match_id>', methods=['PUT'])
def update_match(match_id):
    match = HelpRequestMatch.query.get_or_404(match_id)
    data = request.get_json() or {}

    if 'status' in data:
        if data['status'] not in MATCH_STATUSES:
            return jsonify({'error': f"status must be one of {sorted(MATCH_STATUSES)}"}), 400
        match.status = data['status']
        match.decision_at = datetime.now(timezone.utc)

    for field in ['distance_km', 'skill_score', 'global_score', 'tutor_id']:
        if field in data:
            setattr(match, field, data[field])

    for field in ['notified_at', 'decision_at']:
        if field in data:
            value = data[field]
            if value is None:
                setattr(match, field, None)
            elif isinstance(value, str):
                try:
                    setattr(match, field, datetime.fromisoformat(value))
                except ValueError:
                    return jsonify({'error': f'{field} must be ISO format'}), 400
            else:
                setattr(match, field, value)

    db.session.commit()
    return jsonify({'message': 'Help request match updated successfully'}), 200


@bp.route('/matches/<int:match_id>', methods=['DELETE'])
def delete_match(match_id):
    match = HelpRequestMatch.query.get_or_404(match_id)
    db.session.delete(match)
    db.session.commit()
    return jsonify({'message': 'Help request match deleted successfully'}), 200


# ----- Instant Help Requests -----
@instant_bp.route('/help-requests', methods=['POST'])
def create_instant_help_request():
    """Crée une Aide Express (is_instant=True, status='searching')"""
    data = request.get_json() or {}
    
    if 'student_id' not in data or 'subject_id' not in data:
        return jsonify({'error': 'student_id and subject_id are required'}), 400
    
    # Vérifier que c'est un étudiant (devrait être vérifié côté auth)
    # Pour l'instant, on accepte
    
    help_request = HelpRequest(
        student_id=data['student_id'],
        subject_id=data['subject_id'],
        objective=data.get('objective', 'Aide express'),
        mode=data.get('mode', 'online'),
        latitude=data.get('latitude') or data.get('lat'),
        longitude=data.get('longitude') or data.get('lng'),
        description=data.get('description') or data.get('note'),
        duration_min=data.get('duration_min'),
        budget_cents=data.get('budget_cents'),
        is_instant=True,
        status='searching',  # Statut pour aide express
    )
    
    db.session.add(help_request)
    db.session.commit()
    
    # Notifier les tuteurs via notification-service
    try:
        # Récupérer les tuteurs qui enseignent cette matière
        tutors = ServiceClient.get_tutors_for_subject(data['subject_id'], on_duty_only=True)
        tutor_ids = [t['id'] for t in tutors[:10]]  # Top 10
        
        if tutor_ids:
            ServiceClient.notify_tutors(
                tutor_ids,
                title="Nouvelle demande d'aide",
                body=f"Demande en {data['subject_id']}",
                data={
                    'type': 'new_help_request',
                    'help_request_id': str(help_request.id),
                    'subject_id': str(data['subject_id']),
                }
            )
    except Exception as e:
        print(f"Erreur notification tuteurs: {e}")
    
    return jsonify({'id': help_request.id}), 201


@instant_bp.route('/help-requests/<int:help_request_id>/accept', methods=['POST'])
def accept_instant_help_request(help_request_id):
    """Tuteur accepte une Aide Express"""
    data = request.get_json() or {}
    tutor_id = data.get('tutor_id')
    
    if not tutor_id:
        return jsonify({'error': 'tutor_id is required'}), 400
    
    # Vérifier que c'est un tuteur via user-service
    if not ServiceClient.is_tutor(tutor_id):
        return jsonify({'error': 'Utilisateur n\'est pas un tuteur'}), 403
    
    help_request = HelpRequest.query.get_or_404(help_request_id)
    
    # Vérifier que c'est une demande instantanée
    if not help_request.is_instant:
        return jsonify({'error': 'Demande non instantanée'}), 400
    
    # Conflit si accepté par un autre tuteur
    if help_request.status == 'accepted' and help_request.accepted_tutor_id:
        if help_request.accepted_tutor_id != tutor_id:
            return jsonify({'error': 'Déjà acceptée par un autre tuteur'}), 409
    
    # Idempotence si c'est déjà moi
    if help_request.status == 'accepted' and help_request.accepted_tutor_id == tutor_id:
        return jsonify({
            'ok': True,
            'help_request_id': help_request.id,
            'status': help_request.status,
            'accepted_tutor_id': help_request.accepted_tutor_id,
            'is_instant': help_request.is_instant,
        }), 200
    
    help_request.status = 'accepted'
    help_request.accepted_tutor_id = tutor_id
    help_request.accepted_at = datetime.now(timezone.utc)
    
    db.session.commit()
    
    return jsonify({
        'ok': True,
        'help_request_id': help_request.id,
        'status': help_request.status,
        'accepted_tutor_id': tutor_id,
        'is_instant': help_request.is_instant,
    }), 200


# ----- Tutor Matches -----
@bp.route('/tutors/me/matches', methods=['GET'])
def get_tutor_matches():
    """Renvoie les demandes compatibles pour le tuteur connecté"""
    tutor_id = request.args.get('tutor_id', type=int)
    if not tutor_id:
        return jsonify({'error': 'tutor_id is required'}), 400
    
    # Vérifier que c'est un tuteur via user-service
    if not ServiceClient.is_tutor(tutor_id):
        return jsonify({'error': 'Utilisateur n\'est pas un tuteur'}), 403
    
    # Récupérer le tuteur pour sa localisation
    tutor = ServiceClient.get_user(tutor_id)
    if not tutor:
        return jsonify({'error': 'Tuteur introuvable'}), 404
    
    # Récupérer les matières du tuteur depuis subject-service
    tutor_subject_ids = ServiceClient.get_tutor_subjects(tutor_id)
    if not tutor_subject_ids:
        return jsonify([]), 200
    
    mode = request.args.get('mode')
    max_distance_km = request.args.get('max_distance_km', 20.0, type=float)
    include_without_location = request.args.get('include_without_location', 'false').lower() == 'true'
    sort_by = request.args.get('sort_by', 'distance')
    order = request.args.get('order', 'asc')
    page = request.args.get('page', 1, type=int)
    page_size = request.args.get('page_size', 20, type=int)
    
    # Filtrer par matières et statut
    query = HelpRequest.query.filter(
        HelpRequest.subject_id.in_(tutor_subject_ids),
        HelpRequest.status.in_(['searching', 'pending']),
        HelpRequest.student_id != tutor_id  # Exclure ses propres demandes
    )
    
    if mode:
        query = query.filter(HelpRequest.mode == mode)
    
    help_requests = query.order_by(HelpRequest.created_at.desc()).all()
    
    # Calculer les distances et filtrer
    tutor_lat = tutor.get('latitude')
    tutor_lon = tutor.get('longitude')
    tutor_has_location = tutor_lat is not None and tutor_lon is not None
    effective_include_wo_loc = include_without_location or not tutor_has_location
    
    enriched = []
    for hr in help_requests:
        dist = None
        if tutor_has_location and hr.latitude and hr.longitude:
            dist = ServiceClient.calculate_distance(
                tutor_lat, tutor_lon,
                hr.latitude, hr.longitude
            )
        
        if dist is None and not effective_include_wo_loc:
            continue
        if dist is not None and max_distance_km > 0.0 and dist > max_distance_km:
            continue
        
        enriched.append({
            'hr': hr,
            'distance': dist
        })
    
    # Trier
    reverse = (order.lower() == 'desc')
    if sort_by == 'created_at':
        enriched.sort(key=lambda x: (x['hr'].created_at or datetime.min), reverse=reverse)
    else:
        def dist_key(x):
            d = x['distance']
            if d is None:
                return float('inf') if not reverse else float('-inf')
            return d
        enriched.sort(key=dist_key, reverse=reverse)
    
    # Paginer
    start = (page - 1) * page_size
    end = start + page_size
    paged = enriched[start:end]
    
    # Formater la réponse
    results = []
    for item in paged:
        hr = item['hr']
        dist = item['distance']
        results.append({
            'request': hr.to_dict(include_matches=False),
            'distance_km': round(dist, 2) if dist is not None else None,
        })
    
    return jsonify(results), 200


# ----- Pricing Estimate -----
@pricing_bp.route('/estimate', methods=['GET'])
def pricing_estimate():
    """Estimation de prix basée sur offre/demande"""
    subject_id = request.args.get('subject_id', type=int)
    latitude = request.args.get('latitude', type=float)
    longitude = request.args.get('longitude', type=float)
    duration_min = request.args.get('duration_min', type=int)
    mode = request.args.get('mode', 'online')
    alpha = request.args.get('alpha', 0.5, type=float)
    
    if not all([subject_id, latitude, longitude, duration_min]):
        return jsonify({'error': 'subject_id, latitude, longitude, duration_min are required'}), 400
    
    # Récupérer la matière depuis subject-service
    subject = ServiceClient.get_subject(subject_id)
    if not subject:
        return jsonify({'error': 'Matière introuvable'}), 404
    
    difficulty = subject.get('difficulty', 1)
    window_min = subject.get('demand_window_minutes', 60)
    
    # Calculer supply (tuteurs disponibles) depuis user-service
    tutors = ServiceClient.get_tutors_for_subject(subject_id, on_duty_only=True)
    supply = len(tutors)
    
    # Calculer demand (demandes récentes) depuis matching-service
    since = datetime.now(timezone.utc) - timedelta(minutes=window_min)
    demand_count = HelpRequest.query.filter(
        HelpRequest.subject_id == subject_id,
        HelpRequest.created_at >= since
    ).count()
    demand = demand_count
    
    # Base par difficulté
    base_per_hour_cents = {
        1: 2500,  # 25.00 CAD
        2: 3000,
        3: 3500,
        4: 4000,
        5: 4500,  # 45.00 CAD
    }.get(difficulty, 3000)
    
    duration_hours = max(duration_min / 60.0, 0.25)
    base_price = int(round(base_per_hour_cents * duration_hours))
    
    # Multiplicateur mode
    mode_mult = 1.0
    if mode == 'in_person':
        mode_mult = 1.10  # 10% pour le déplacement
    elif mode == 'hybrid':
        mode_mult = 1.05
    
    # Surge dynamique (offre/demande)
    scarcity_index = (demand + 1) / (supply + 1) if supply > 0 else 1.0
    surge_mult = 1 + alpha * (scarcity_index - 1)
    
    # Prix final
    price_cents = int(round(base_price * mode_mult * surge_mult))
    hourly_cents = int(round(base_per_hour_cents * mode_mult * surge_mult))
    mode_surcharge_pct = round((mode_mult - 1.0) * 100.0, 2)
    
    return jsonify({
        'subject_id': subject_id,
        'base_hourly_cents': base_per_hour_cents,
        'surge_multiplier': round(surge_mult, 2),
        'mode_surcharge_pct': mode_surcharge_pct,
        'hourly_cents': hourly_cents,
        'estimated_total_cents': price_cents,
        'scarcity_index': round(scarcity_index, 2),
        'supply_count': supply,
        'demand_count': demand,
        'currency': 'cad'
    }), 200


# ----- Advanced Tutor Search -----
@bp.route('/tutors/me/accept-request', methods=['POST'])
def tutor_accept_request():
    """Tuteur accepte une demande (instantanée ou planifiée)"""
    data = request.get_json() or {}
    tutor_id = request.args.get('tutor_id', type=int) or data.get('tutor_id')
    help_request_id = request.args.get('help_request_id', type=int) or data.get('help_request_id')
    
    if not tutor_id:
        return jsonify({'error': 'tutor_id is required'}), 400
    if not help_request_id:
        return jsonify({'error': 'help_request_id is required'}), 400
    
    # Vérifier que c'est un tuteur via user-service
    if not ServiceClient.is_tutor(tutor_id):
        return jsonify({'error': 'Utilisateur n\'est pas un tuteur'}), 403
    
    help_request = HelpRequest.query.get_or_404(help_request_id)
    
    # Si c'est une demande instantanée
    if help_request.is_instant:
        # Conflit si accepté par un autre tuteur
        if help_request.status == 'accepted' and help_request.accepted_tutor_id:
            if help_request.accepted_tutor_id != tutor_id:
                return jsonify({'error': 'Déjà acceptée par un autre tuteur'}), 409
        
        # Idempotence si c'est déjà moi
        if help_request.status == 'accepted' and help_request.accepted_tutor_id == tutor_id:
            return jsonify({
                'ok': True,
                'help_request_id': help_request.id,
                'status': help_request.status,
                'accepted_tutor_id': help_request.accepted_tutor_id,
                'is_instant': help_request.is_instant,
            }), 200
        
        help_request.status = 'accepted'
        help_request.accepted_tutor_id = tutor_id
        help_request.accepted_at = datetime.now(timezone.utc)
        
        db.session.commit()
        
        return jsonify({
            'ok': True,
            'help_request_id': help_request.id,
            'status': help_request.status,
            'accepted_tutor_id': tutor_id,
            'is_instant': help_request.is_instant,
        }), 200
    
    # Demande planifiée - nécessite availability_id et scheduled_for
    availability_id = data.get('availability_id')
    scheduled_for = data.get('scheduled_for')
    
    if not availability_id or not scheduled_for:
        return jsonify({'error': 'availability_id and scheduled_for are required for scheduled requests'}), 400
    
    # Créer le booking via booking-service
    try:
        booking = ServiceClient.create_booking(
            student_id=help_request.student_id,
            tutor_id=tutor_id,
            availability_id=availability_id,
            scheduled_for=scheduled_for,
            help_request_id=help_request_id
        )
        
        help_request.status = 'matched'
        help_request.accepted_tutor_id = tutor_id
        help_request.accepted_at = datetime.now(timezone.utc)
        
        db.session.commit()
        
        return jsonify({
            'ok': True,
            'help_request_id': help_request.id,
            'booking': booking,
            'status': help_request.status,
        }), 200
        
    except Exception as e:
        return jsonify({'error': f'Erreur création booking: {str(e)}'}), 500


@bp.route('/tutors/advanced-search', methods=['GET'])
def advanced_search_tutors():
    """Recherche avancée de tuteurs"""
    subject_id = request.args.get('subject_id', type=int)
    latitude = request.args.get('latitude', type=float)
    longitude = request.args.get('longitude', type=float)
    max_distance_km = request.args.get('max_distance_km', 20.0, type=float)
    desired_day_of_week = request.args.get('desired_day_of_week', type=int)
    desired_start_time = request.args.get('desired_start_time')
    desired_end_time = request.args.get('desired_end_time')
    mode = request.args.get('mode')
    on_duty_only = request.args.get('on_duty_only', 'true').lower() == 'true'
    
    if not all([subject_id, latitude, longitude]):
        return jsonify({'error': 'subject_id, latitude, longitude are required'}), 400
    
    # Récupérer les tuteurs depuis user-service
    tutors = ServiceClient.get_tutors_for_subject(subject_id, on_duty_only=on_duty_only)
    
    results = []
    for tutor in tutors:
        # Filtrer par distance
        if tutor.get('latitude') is None or tutor.get('longitude') is None:
            continue
        
        dist = ServiceClient.calculate_distance(
            latitude, longitude,
            tutor['latitude'], tutor['longitude']
        )
        
        if dist > max_distance_km:
            continue
        
        # TODO: Filtrer par disponibilité si desired_day_of_week fourni
        # Nécessite appel à user-service pour récupérer les availabilities
        
        # Récupérer les notes depuis review-service
        rating = ServiceClient.get_tutor_rating(tutor['id'])
        
        results.append({
            'tutor': tutor,
            'distance_km': round(dist, 2),
            'average_rating': rating.get('average_rating'),
        })
    
    # Trier par note puis distance
    results.sort(key=lambda r: (
        r.get('average_rating') or 0,
        -r.get('distance_km', float('inf'))
    ), reverse=True)
    
    return jsonify(results), 200
