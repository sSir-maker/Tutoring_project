import requests
import jwt
import os
from flask import request, jsonify
from ..core.config import Config

def _get_user_id_from_token(request_obj):
    """Extrait l'ID de l'utilisateur du token JWT"""
    auth_header = request_obj.headers.get('Authorization', '')
    if not auth_header.startswith('Bearer '):
        return None
    
    token = auth_header.replace('Bearer ', '').strip()
    if not token:
        return None
    
    try:
        # Récupérer la clé secrète JWT depuis les variables d'environnement
        jwt_secret = os.environ.get('JWT_SECRET', Config.SECRET_KEY)
        jwt_algorithm = os.environ.get('JWT_ALG', 'HS256')
        
        # Décoder et vérifier le token JWT
        decoded = jwt.decode(token, jwt_secret, algorithms=[jwt_algorithm])
        # flask-jwt-extended stocke l'ID dans 'sub' par défaut
        user_id = decoded.get('sub') or decoded.get('identity')
        # Convertir en int si c'est une string
        if user_id:
            try:
                return int(user_id)
            except (ValueError, TypeError):
                return user_id
        return None
    except jwt.ExpiredSignatureError:
        print("[JWT] Token expired")
        return None
    except jwt.InvalidTokenError as e:
        print(f"[JWT] Invalid token: {e}")
        return None
    except Exception as e:
        print(f"[JWT] Error decoding token: {e}")
        return None


def _get_user_from_auth_service(auth_user_id):
    """Récupère l'email de l'utilisateur depuis auth-service et trouve l'utilisateur dans user-service"""
    try:
        # Récupérer l'email depuis auth-service (via SQLite interne)
        # On va plutôt chercher directement dans user-service par l'email
        # Pour cela, on doit d'abord avoir l'email...
        # Solution: chercher dans user-service par l'ID auth, si pas trouvé, retourner None
        response = requests.get(
            f'{Config.USER_SERVICE_URL}/users/{auth_user_id}',
            timeout=5
        )
        if response.status_code == 200:
            return response.json()
        return None
    except Exception as e:
        print(f"[Routing] Error getting user: {e}")
        return None


def _get_email_from_token(request_obj):
    """Extrait l'email de l'utilisateur du token JWT"""
    auth_header = request_obj.headers.get('Authorization', '')
    if not auth_header.startswith('Bearer '):
        return None
    
    token = auth_header.replace('Bearer ', '').strip()
    if not token:
        return None
    
    try:
        jwt_secret = os.environ.get('JWT_SECRET', Config.SECRET_KEY)
        jwt_algorithm = os.environ.get('JWT_ALG', 'HS256')
        decoded = jwt.decode(token, jwt_secret, algorithms=[jwt_algorithm])
        return decoded.get('email')
    except Exception as e:
        print(f"[JWT] Error extracting email: {e}")
        return None


def _get_user_id_in_user_service(request_obj):
    """
    Trouve l'ID de l'utilisateur dans user-service.
    Utilise l'email du JWT pour trouver l'utilisateur.
    """
    email = _get_email_from_token(request_obj)
    if email:
        try:
            response = requests.get(
                f'{Config.USER_SERVICE_URL}/users/by-email/{email}',
                timeout=5
            )
            if response.status_code == 200:
                user_data = response.json()
                return user_data.get('id')
        except Exception as e:
            print(f"[Routing] Error finding user by email: {e}")
    
    # Fallback: utiliser l'ID du token
    return _get_user_id_from_token(request_obj)

def route_request(path, request_obj):
    """Route les requêtes vers le service approprié"""
    
    # Vérifier l'authentification si nécessaire
    from .auth_middleware import check_auth
    is_auth, auth_error = check_auth(path)
    if not is_auth:
        if auth_error:
            return auth_error[0], auth_error[1]
        return jsonify({'error': 'Authentication required'}), 401
    
    # Mapping des endpoints du frontend vers les services backend
    service_url = None
    service_path = None
    
    # Auth endpoints
    if path == 'login' or path.startswith('login'):
        service_url = Config.AUTH_SERVICE_URL
        service_path = f'auth/{path}'
    elif path == 'google-login' or path.startswith('google-login'):
        service_url = Config.AUTH_SERVICE_URL
        service_path = f'auth/{path}'
    elif path.startswith('register/'):
        # /register/student ou /register/tutor
        service_url = Config.AUTH_SERVICE_URL
        service_path = f'auth/{path}'
    elif path.startswith('auth/'):
        service_url = Config.AUTH_SERVICE_URL
        service_path = path
    
    # Subject endpoints
    elif path.startswith('subjects') or path.startswith('subject/'):
        service_url = Config.SUBJECT_SERVICE_URL
        # Convertir /subjects/ en /subject/
        if path.startswith('subjects'):
            service_path = path.replace('subjects', 'subject', 1)
        else:
            service_path = path
    
    # User endpoints
    elif path == 'me' or path.startswith('me/'):
        service_url = Config.USER_SERVICE_URL
        # Extraire l'ID de l'utilisateur dans user-service (via email du JWT)
        user_id = _get_user_id_in_user_service(request_obj)
        if user_id:
            # /me -> /users/{user_id}
            if path == 'me':
                service_path = f'users/{user_id}'
            else:
                # /me/profile -> /users/{user_id}/profile
                # /me/location -> /users/{user_id}/location
                # /me/devices -> /users/{user_id}/devices
                # /me/next-exam -> /users/{user_id}/next-exam
                sub_path = path.replace('me/', '')
                service_path = f'users/{user_id}/{sub_path}'
        else:
            # Si pas de token, retourner une erreur
            return jsonify({'error': 'Authentication required'}), 401
    elif path.startswith('users/') or path.startswith('user/'):
        service_url = Config.USER_SERVICE_URL
        service_path = path.replace('user/', 'users/', 1)
    
    # Tutor endpoints
    elif path.startswith('tutors/'):
        # /tutors/me/settings -> /users/{user_id}/tutor-settings
        # /tutors/me/status -> /users/{user_id}/tutor-status
        # /tutors/me/weekly-availability -> /users/{user_id}/weekly-availability
        if path.startswith('tutors/me/'):
            service_url = Config.USER_SERVICE_URL
            user_id = _get_user_id_in_user_service(request_obj)
            if not user_id:
                return jsonify({'error': 'Authentication required'}), 401
            sub_path = path.replace('tutors/me/', '')
            if sub_path == 'settings':
                service_path = f'users/{user_id}/tutor-settings'
            elif sub_path == 'status':
                service_path = f'users/{user_id}/tutor-status'
            elif sub_path == 'weekly-availability':
                service_path = f'users/{user_id}/weekly-availability'
            elif sub_path == 'matches' or sub_path.startswith('matches'):
                # Redirect to matching-service avec tutor_id
                service_url = Config.MATCHING_SERVICE_URL
                service_path = f'matching/tutors/me/matches'
                # Ajouter tutor_id aux query params (sera fait plus bas)
            elif sub_path == 'accept-request':
                # Redirect to matching-service for instant requests
                service_url = Config.MATCHING_SERVICE_URL
                service_path = f'matching/tutors/me/accept-request'
            else:
                service_path = f'users/{user_id}/{sub_path}'
        # /tutors/{id}/profile, /tutors/{id}/subjects, /tutors/{id}/availabilities -> user-service ou subject-service
        elif '/profile' in path or '/availabilities' in path:
            service_url = Config.USER_SERVICE_URL
            service_path = path.replace('tutors/', 'users/')
        elif '/subjects' in path:
            service_url = Config.SUBJECT_SERVICE_URL
            service_path = path.replace('tutors/', 'subject/tutor/')
        elif path.startswith('tutors/advanced-search'):
            service_url = Config.MATCHING_SERVICE_URL
            service_path = path.replace('tutors/', '')
        elif path.startswith('tutors/me/matches'):
            service_url = Config.MATCHING_SERVICE_URL
            service_path = path.replace('tutors/', '')
        else:
            # Par défaut, vers user-service
            service_url = Config.USER_SERVICE_URL
            service_path = path
    
    # Booking endpoints
    elif path == 'bookings/me' or path.startswith('bookings/me'):
        service_url = Config.BOOKING_SERVICE_URL
        # Extraire l'ID de l'utilisateur du JWT pour /bookings/me
        user_id = _get_user_id_from_token(request_obj)
        if user_id:
            # /bookings/me -> /booking/instant-bookings?student_id={user_id} ou tutor_id={user_id}
            # Pour l'instant, on utilise student_id par défaut
            service_path = 'booking/instant-bookings'
            # Les params seront ajoutés plus tard dans la fonction
        else:
            return jsonify({'error': 'Authentication required'}), 401
    elif path.startswith('bookings/'):
        service_url = Config.BOOKING_SERVICE_URL
        # Convertir /bookings/ en /booking/
        service_path = path.replace('bookings', 'booking', 1)
    elif path.startswith('booking/'):
        service_url = Config.BOOKING_SERVICE_URL
        service_path = path
    
    # Help requests (matching service)
    elif path.startswith('help-requests/'):
        service_url = Config.MATCHING_SERVICE_URL
        service_path = f'matching/{path}'
    
    # Matching endpoints
    elif path.startswith('matching/'):
        service_url = Config.MATCHING_SERVICE_URL
        service_path = path
    
    # Chat endpoints
    elif path.startswith('chat/') or path.startswith('ws/'):
        service_url = Config.CHAT_SERVICE_URL
        service_path = path
    
    # Review endpoints
    elif path.startswith('review/') or path.startswith('reviews/'):
        service_url = Config.REVIEW_SERVICE_URL
        service_path = path.replace('reviews/', 'review/', 1)
    
    # Notification endpoints
    elif path.startswith('notification/'):
        service_url = Config.NOTIFICATION_SERVICE_URL
        service_path = path.replace('notification/', '')
    
    # Payments endpoints
    elif path.startswith('payments/'):
        service_url = Config.PAYMENTS_SERVICE_URL
        service_path = path
    
    # Upload endpoints
    elif path == 'upload' or path.startswith('upload'):
        service_url = Config.UPLOAD_SERVICE_URL
        service_path = path
    
    # Pricing endpoints
    elif path.startswith('pricing/'):
        service_url = Config.MATCHING_SERVICE_URL
        service_path = path  # /pricing/estimate -> /pricing/estimate
    
    # Instant endpoints
    elif path.startswith('instant/'):
        service_url = Config.MATCHING_SERVICE_URL
        service_path = path  # /instant/help-requests -> /instant/help-requests
    
    else:
        return jsonify({'error': 'Service not found', 'path': path}), 404
    
    # Construire l'URL complète
    url = f"{service_url}/{service_path}"
    
    # Préparer les headers
    headers = dict(request_obj.headers)
    headers.pop('Host', None)
    
    # Préparer les paramètres de requête
    params = request_obj.args.to_dict()
    
    # Ajouter tutor_id aux params pour /tutors/me/matches
    if path.startswith('tutors/me/matches') or (path.startswith('tutors/me/') and 'matches' in path):
        user_id = _get_user_id_in_user_service(request_obj)
        if user_id:
            params['tutor_id'] = user_id
    
    # Ajouter user_id aux params pour /bookings/me
    if path == 'bookings/me' or path.startswith('bookings/me'):
        user_id = _get_user_id_from_token(request_obj)
        if user_id:
            params['student_id'] = user_id
    
    try:
        # Gérer les données de la requête
        data = None
        content_type = headers.get('Content-Type', '')
        
        # Si c'est form-data (application/x-www-form-urlencoded), convertir en JSON pour certains endpoints
        if 'application/x-www-form-urlencoded' in content_type:
            form_data = request_obj.form.to_dict()
            # Pour /login, convertir username en email si nécessaire
            if path == 'login' and 'username' in form_data and 'email' not in form_data:
                form_data['email'] = form_data.pop('username')
            data = form_data
            # Changer le Content-Type pour JSON si on convertit
            headers['Content-Type'] = 'application/json'
        elif request_obj.is_json:
            data = request_obj.get_json()
        elif request_obj.data:
            # Données brutes
            data = request_obj.data
        
        # Faire la requête vers le service
        if request_obj.method == 'GET':
            response = requests.get(url, headers=headers, params=params, timeout=30)
        elif request_obj.method == 'POST':
            if data and 'application/json' in headers.get('Content-Type', ''):
                response = requests.post(url, headers=headers, json=data, params=params, timeout=30)
            elif data:
                response = requests.post(url, headers=headers, data=data, params=params, timeout=30)
            else:
                response = requests.post(url, headers=headers, params=params, timeout=30)
        elif request_obj.method == 'PUT':
            if data and 'application/json' in headers.get('Content-Type', ''):
                response = requests.put(url, headers=headers, json=data, params=params, timeout=30)
            elif data:
                response = requests.put(url, headers=headers, data=data, params=params, timeout=30)
            else:
                response = requests.put(url, headers=headers, params=params, timeout=30)
        elif request_obj.method == 'DELETE':
            response = requests.delete(url, headers=headers, params=params, timeout=30)
        elif request_obj.method == 'PATCH':
            if data and 'application/json' in headers.get('Content-Type', ''):
                response = requests.patch(url, headers=headers, json=data, params=params, timeout=30)
            elif data:
                response = requests.patch(url, headers=headers, data=data, params=params, timeout=30)
            else:
                response = requests.patch(url, headers=headers, params=params, timeout=30)
        else:
            return jsonify({'error': 'Method not allowed'}), 405
        
        # Retourner la réponse du service
        try:
            return jsonify(response.json()), response.status_code
        except ValueError:
            # Si la réponse n'est pas JSON, retourner le texte brut
            return response.text, response.status_code
        
    except requests.exceptions.RequestException as e:
        return jsonify({
            'error': 'Service unavailable',
            'message': str(e)
        }), 503

