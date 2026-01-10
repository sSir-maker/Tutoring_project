from flask import Blueprint, request, jsonify, current_app
from flask_jwt_extended import create_access_token, jwt_required
from werkzeug.security import generate_password_hash
import requests
from . import db
from .models import User

bp = Blueprint('auth', __name__, url_prefix='/auth')

def create_user_in_user_service(user_id, email, password, first_name=None, last_name=None, is_tutor=False):
    """Crée l'utilisateur dans le service user après l'inscription"""
    try:
        user_service_url = current_app.config.get('USER_SERVICE_URL', 'http://user-service:5000')
        # Utiliser le même hash de mot de passe
        from werkzeug.security import generate_password_hash
        user_data = {
            'email': email,
            'hashed_password': generate_password_hash(password),
            'first_name': first_name,
            'last_name': last_name,
            'is_tutor': is_tutor
        }
        response = requests.post(
            f'{user_service_url}/users/',
            json=user_data,
            timeout=5
        )
        if response.status_code in [200, 201]:
            # Vérifier si l'ID correspond, sinon mettre à jour
            response_data = response.json()
            created_user_id = response_data.get('id')
            if created_user_id != user_id:
                # Les IDs ne correspondent pas, on devra utiliser l'email pour la recherche
                # ou synchroniser les IDs. Pour l'instant, on accepte.
                print(f"Attention: ID utilisateur différent (auth: {user_id}, user: {created_user_id})")
            return created_user_id  # Retourner l'ID de l'utilisateur créé
        else:
            # Log l'erreur mais ne bloque pas l'inscription
            print(f"Erreur création utilisateur dans user-service: {response.status_code} - {response.text}")
            return None
    except Exception as e:
        # Log l'erreur mais ne bloque pas l'inscription
        print(f"Exception lors de la création utilisateur dans user-service: {str(e)}")
        return None

@bp.route('/register', methods=['POST'])
def register():
    data = request.get_json()
    
    # Vérification si l'utilisateur existe déjà
    if User.query.filter_by(email=data['email']).first():
        return jsonify({'error': 'User already exists'}), 400
    
    # Création du nouvel utilisateur
    user = User(
        email=data['email'],
        first_name=data.get('first_name'),
        last_name=data.get('last_name')
    )
    user.set_password(data['password'])
    
    db.session.add(user)
    db.session.commit()
    
    return jsonify({'message': 'User created successfully'}), 201

@bp.route('/register/student', methods=['POST'])
def register_student():
    """Inscription d'un étudiant"""
    data = request.get_json()
    
    # Vérification si l'utilisateur existe déjà
    if User.query.filter_by(email=data['email']).first():
        return jsonify({'error': 'User already exists'}), 400
    
    # Création du nouvel utilisateur (étudiant)
    user = User(
        email=data['email'],
        first_name=data.get('first_name'),
        last_name=data.get('last_name'),
        is_tutor=False
    )
    user.set_password(data['password'])
    
    db.session.add(user)
    db.session.commit()
    
    # Créer l'utilisateur dans le service user
    create_user_in_user_service(
        user.id,
        data['email'],
        data['password'],
        first_name=data.get('first_name'),
        last_name=data.get('last_name'),
        is_tutor=False
    )
    
    return jsonify({
        'message': 'Student registered successfully',
        'user_id': user.id
    }), 201

@bp.route('/register/tutor', methods=['POST'])
def register_tutor():
    """Inscription d'un tuteur"""
    data = request.get_json()
    
    # Vérifier que les matières sont fournies
    subjects = data.get('subjects', [])
    if not subjects or not isinstance(subjects, list) or len(subjects) == 0:
        return jsonify({'error': 'Au moins une matière est requise pour un tuteur'}), 400
    
    # Vérification si l'utilisateur existe déjà
    if User.query.filter_by(email=data['email']).first():
        return jsonify({'error': 'User already exists'}), 400
    
    # Création du nouvel utilisateur (tuteur)
    user = User(
        email=data['email'],
        first_name=data.get('first_name'),
        last_name=data.get('last_name'),
        is_tutor=True
    )
    user.set_password(data['password'])
    
    db.session.add(user)
    db.session.commit()
    
    # Créer l'utilisateur dans le service user
    user_service_user_id = create_user_in_user_service(
        user.id,
        data['email'],
        data['password'],
        first_name=data.get('first_name'),
        last_name=data.get('last_name'),
        is_tutor=True
    )
    
    # Utiliser l'ID de user-service si disponible, sinon celui de auth-service
    final_user_id = user_service_user_id if user_service_user_id else user.id
    
    # Assigner les matières au tuteur via subject-service
    try:
        subject_service_url = current_app.config.get('SUBJECT_SERVICE_URL', 'http://subject-service:5000')
        subject_response = requests.post(
            f'{subject_service_url}/subject/tutors/{final_user_id}/subjects',
            json={'subject_ids': subjects},
            timeout=5
        )
        if subject_response.status_code not in [200, 201]:
            print(f"Erreur assignation matières: {subject_response.status_code} - {subject_response.text}")
            # Ne pas bloquer l'inscription si l'assignation des matières échoue
    except Exception as e:
        print(f"Exception lors de l'assignation des matières: {str(e)}")
        # Ne pas bloquer l'inscription si l'assignation des matières échoue
    
    return jsonify({
        'message': 'Tutor registered successfully',
        'user_id': final_user_id
    }), 201

@bp.route('/login', methods=['POST'])
def login():
    data = request.get_json()
    # Gérer à la fois email et username (le frontend envoie username)
    email = data.get('email') or data.get('username')
    if not email:
        return jsonify({'error': 'Email or username required'}), 400
    
    user = User.query.filter_by(email=email).first()
    
    if user and user.check_password(data['password']):
        # Inclure l'email dans les claims additionnels du JWT
        additional_claims = {'email': user.email}
        access_token = create_access_token(identity=user.id, additional_claims=additional_claims)
        return jsonify({
            'access_token': access_token,
            'token_type': 'bearer',
            'user_id': user.id,
            'email': user.email
        }), 200
    
    return jsonify({'error': 'Invalid credentials'}), 401

@bp.route('/verify', methods=['GET'])
@jwt_required()
def verify_token():
    return jsonify({'valid': True}), 200

@bp.route('/google-login', methods=['POST'])
def google_login():
    """Authentification via Google OAuth"""
    data = request.get_json() or {}
    token = data.get('token')
    
    if not token:
        return jsonify({'error': 'Token Google requis'}), 400
    
    # Vérifier le token Google
    try:
        from google.oauth2 import id_token
        from google.auth.transport import requests as google_requests
        import os
        
        google_client_id = os.environ.get('GOOGLE_CLIENT_ID', 'CHANGE_ME')
        idinfo = id_token.verify_oauth2_token(token, google_requests.Request(), google_client_id)
        
        if not idinfo:
            return jsonify({'error': 'Token Google invalide'}), 401
        
        email = idinfo.get('email')
        google_id = idinfo.get('sub')
        
        if not email or not google_id:
            return jsonify({'error': 'Informations Google incomplètes'}), 401
        
        # Récupérer ou créer l'utilisateur via user-service
        user_service_url = os.environ.get('USER_SERVICE_URL', 'http://user-service:5000')
        
        # Chercher l'utilisateur par google_id
        import requests
        response = requests.get(f'{user_service_url}/users', params={'google_id': google_id}, timeout=5)
        
        user = None
        if response.status_code == 200:
            users = response.json()
            user = next((u for u in users if u.get('google_id') == google_id), None)
        
        # Si l'utilisateur n'existe pas, le créer
        if not user:
            # Créer l'utilisateur
            user_data = {
                'email': email,
                'google_id': google_id,
                'is_tutor': False,
                'first_name': idinfo.get('given_name', ''),
                'last_name': idinfo.get('family_name', ''),
            }
            create_response = requests.post(f'{user_service_url}/users', json=user_data, timeout=5)
            if create_response.status_code in [200, 201]:
                user = create_response.json()
            else:
                return jsonify({'error': 'Erreur lors de la création de l\'utilisateur'}), 500
        
        # Générer le token JWT
        access_token = create_access_token(identity=user['id'])
        
        return jsonify({
            'access_token': access_token,
            'token_type': 'bearer',
            'user_id': user['id']
        }), 200
        
    except Exception as e:
        print(f"Erreur Google login: {e}")
        return jsonify({'error': 'Erreur lors de la vérification du token Google'}), 401