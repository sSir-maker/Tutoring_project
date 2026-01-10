from flask import Blueprint, request, jsonify
from . import db
from .models import Subject, TutorSubject

bp = Blueprint('subject', __name__, url_prefix='/subject')

# Routes pour les sujets (subjects)
@bp.route('/', methods=['GET'])
def get_subjects():
    """Récupérer la liste des sujets avec filtres optionnels"""
    level = request.args.get('level')
    is_active = request.args.get('is_active', type=bool)
    
    query = Subject.query
    if level:
        query = query.filter_by(level=level)
    if is_active is not None:
        query = query.filter_by(is_active=is_active)
    
    subjects = query.all()
    return jsonify([subject.to_dict() for subject in subjects]), 200

@bp.route('/<int:subject_id>', methods=['GET'])
def get_subject(subject_id):
    """Récupérer un sujet par son ID"""
    subject = Subject.query.get_or_404(subject_id)
    return jsonify(subject.to_dict()), 200

@bp.route('/', methods=['POST'])
def create_subject():
    """Créer un nouveau sujet"""
    data = request.get_json() or {}

    if 'name' not in data:
        return jsonify({'error': 'name is required'}), 400
    
    subject = Subject(
        name=data['name'],
        level=data.get('level'),
        is_active=data.get('is_active', True)
    )
    
    db.session.add(subject)
    db.session.commit()
    
    return jsonify({
        'id': subject.id,
        'message': 'Subject created successfully'
    }), 201

@bp.route('/<int:subject_id>', methods=['PUT'])
def update_subject(subject_id):
    """Mettre à jour un sujet"""
    subject = Subject.query.get_or_404(subject_id)
    data = request.get_json()
    
    if 'name' in data:
        subject.name = data['name']
    if 'level' in data:
        subject.level = data['level']
    if 'is_active' in data:
        subject.is_active = data['is_active']
    
    db.session.commit()
    
    return jsonify({'message': 'Subject updated successfully'}), 200

@bp.route('/<int:subject_id>', methods=['DELETE'])
def delete_subject(subject_id):
    """Supprimer un sujet"""
    subject = Subject.query.get_or_404(subject_id)
    db.session.delete(subject)
    db.session.commit()
    
    return jsonify({'message': 'Subject deleted successfully'}), 200

# Routes pour les sujets des tuteurs (tutor_subjects)
@bp.route('/tutor/<int:tutor_id>', methods=['GET'])
def get_tutor_subjects(tutor_id):
    """Récupérer tous les sujets d'un tuteur"""
    is_active = request.args.get('is_active', type=bool)
    
    query = TutorSubject.query.filter_by(tutor_id=tutor_id)
    if is_active is not None:
        query = query.filter_by(is_active=is_active)
    
    tutor_subjects = query.all()
    return jsonify([ts.to_dict() for ts in tutor_subjects]), 200

@bp.route('/tutor/<int:tutor_id>/subject/<int:subject_id>', methods=['GET'])
def get_tutor_subject(tutor_id, subject_id):
    """Récupérer un sujet spécifique d'un tuteur"""
    tutor_subject = TutorSubject.query.filter_by(
        tutor_id=tutor_id,
        subject_id=subject_id
    ).first_or_404()
    
    return jsonify(tutor_subject.to_dict()), 200

@bp.route('/tutor/<int:tutor_id>', methods=['POST'])
def add_tutor_subject(tutor_id):
    """Ajouter un sujet à un tuteur"""
    data = request.get_json()
    
    # Vérifier si la combinaison tutor_id + subject_id existe déjà
    existing = TutorSubject.query.filter_by(
        tutor_id=tutor_id,
        subject_id=data['subject_id']
    ).first()
    
    if existing:
        return jsonify({'error': 'Tutor already has this subject'}), 400
    
    # Vérifier que le sujet existe
    subject = Subject.query.get_or_404(data['subject_id'])
    
    tutor_subject = TutorSubject(
        tutor_id=tutor_id,
        subject_id=data['subject_id'],
        proficiency=data.get('proficiency', 3),
        price_per_min=data.get('price_per_min'),
        is_active=data.get('is_active', True)
    )
    
    db.session.add(tutor_subject)
    db.session.commit()
    
    return jsonify({
        'id': tutor_subject.id,
        'message': 'Tutor subject added successfully'
    }), 201

@bp.route('/tutor/<int:tutor_id>/subject/<int:subject_id>', methods=['PUT'])
def update_tutor_subject(tutor_id, subject_id):
    """Mettre à jour un sujet d'un tuteur"""
    tutor_subject = TutorSubject.query.filter_by(
        tutor_id=tutor_id,
        subject_id=subject_id
    ).first_or_404()
    
    data = request.get_json()
    
    if 'proficiency' in data:
        if not (1 <= data['proficiency'] <= 5):
            return jsonify({'error': 'Proficiency must be between 1 and 5'}), 400
        tutor_subject.proficiency = data['proficiency']
    
    if 'price_per_min' in data:
        tutor_subject.price_per_min = data['price_per_min']
    
    if 'is_active' in data:
        tutor_subject.is_active = data['is_active']
    
    db.session.commit()
    
    return jsonify({'message': 'Tutor subject updated successfully'}), 200

@bp.route('/tutor/<int:tutor_id>/subject/<int:subject_id>', methods=['DELETE'])
def remove_tutor_subject(tutor_id, subject_id):
    """Retirer un sujet d'un tuteur"""
    tutor_subject = TutorSubject.query.filter_by(
        tutor_id=tutor_id,
        subject_id=subject_id
    ).first_or_404()
    
    db.session.delete(tutor_subject)
    db.session.commit()
    
    return jsonify({'message': 'Tutor subject removed successfully'}), 200

@bp.route('/tutor-subjects/<int:tutor_subject_id>', methods=['GET'])
def get_tutor_subject_by_id(tutor_subject_id):
    """Récupérer un tutor_subject par son ID"""
    tutor_subject = TutorSubject.query.get_or_404(tutor_subject_id)
    return jsonify(tutor_subject.to_dict()), 200

@bp.route('/tutor-subjects/<int:tutor_subject_id>', methods=['PUT'])
def update_tutor_subject_by_id(tutor_subject_id):
    """Mettre à jour un tutor_subject par son ID"""
    tutor_subject = TutorSubject.query.get_or_404(tutor_subject_id)
    data = request.get_json()
    
    if 'proficiency' in data:
        if not (1 <= data['proficiency'] <= 5):
            return jsonify({'error': 'Proficiency must be between 1 and 5'}), 400
        tutor_subject.proficiency = data['proficiency']
    
    if 'price_per_min' in data:
        tutor_subject.price_per_min = data['price_per_min']
    
    if 'is_active' in data:
        tutor_subject.is_active = data['is_active']
    
    db.session.commit()
    
    return jsonify({'message': 'Tutor subject updated successfully'}), 200

@bp.route('/tutor-subjects/<int:tutor_subject_id>', methods=['DELETE'])
def delete_tutor_subject_by_id(tutor_subject_id):
    """Supprimer un tutor_subject par son ID"""
    tutor_subject = TutorSubject.query.get_or_404(tutor_subject_id)
    db.session.delete(tutor_subject)
    db.session.commit()
    
    return jsonify({'message': 'Tutor subject deleted successfully'}), 200


# ----- Tutor Subjects (endpoint simplifié) -----
@bp.route('/tutors/<int:tutor_id>/subjects', methods=['GET'])
def get_tutor_subjects_simple(tutor_id):
    """Récupère les matières d'un tuteur (endpoint simplifié)"""
    tutor_subjects = TutorSubject.query.filter_by(tutor_id=tutor_id, is_active=True).all()
    subjects = [ts.subject.to_dict() for ts in tutor_subjects if ts.subject]
    return jsonify(subjects), 200


@bp.route('/tutors/<int:tutor_id>/subjects', methods=['POST'])
def set_tutor_subjects(tutor_id):
    """Définit les matières d'un tuteur"""
    data = request.get_json() or {}
    subject_ids = data.get('subject_ids', [])
    
    if not subject_ids:
        return jsonify({'error': 'subject_ids is required'}), 400
    
    # Supprimer les anciennes associations
    TutorSubject.query.filter_by(tutor_id=tutor_id).delete()
    
    # Créer les nouvelles associations
    for subject_id in subject_ids:
        # Vérifier que le sujet existe
        subject = Subject.query.get_or_404(subject_id)
        
        tutor_subject = TutorSubject(
            tutor_id=tutor_id,
            subject_id=subject_id,
            proficiency=3,
            is_active=True
        )
        db.session.add(tutor_subject)
    
    db.session.commit()
    
    # Retourner les matières
    tutor_subjects = TutorSubject.query.filter_by(tutor_id=tutor_id).all()
    subjects = [ts.subject.to_dict() for ts in tutor_subjects if ts.subject]
    
    return jsonify(subjects), 200
