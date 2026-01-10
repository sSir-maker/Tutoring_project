# auth_middleware.py - Middleware d'authentification JWT
from flask import request, jsonify
from .routing import _get_user_id_from_token

# Liste des endpoints qui nécessitent une authentification
PROTECTED_PATHS = [
    'me',
    'me/',
    'bookings',
    'help-requests',
    'tutors/me',
    'instant/',
    'payments/',
    'upload',
    'pricing/',
]

# Liste des endpoints publics (pas d'auth requise)
PUBLIC_PATHS = [
    'login',
    'register/',
    'subjects',
    'subject/',
]

def requires_auth(path: str) -> bool:
    """Détermine si un endpoint nécessite une authentification"""
    # Endpoints publics
    for public_path in PUBLIC_PATHS:
        if path.startswith(public_path) or path == public_path:
            return False
    
    # Endpoints protégés
    for protected_path in PROTECTED_PATHS:
        if path.startswith(protected_path) or path == protected_path:
            return True
    
    # Par défaut, pas d'auth requise (endpoints publics)
    return False

def check_auth(path: str):
    """
    Vérifie l'authentification pour un endpoint.
    Retourne (is_authenticated, error_response)
    """
    if not requires_auth(path):
        return True, None
    
    user_id = _get_user_id_from_token(request)
    if not user_id:
        return False, (jsonify({'error': 'Authentication required'}), 401)
    
    return True, None

