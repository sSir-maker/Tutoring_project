# websocket_routes.py - Routes WebSocket natif
from flask import Blueprint, request
from geventwebsocket.handler import WebSocketHandler
from geventwebsocket import WebSocketError
from .websocket_handler import manager, get_user_from_token, handle_websocket_message

bp = Blueprint('websocket', __name__)


@bp.route('/ws/instant-help/<help_request_id>')
def ws_instant_help(help_request_id):
    """Endpoint WebSocket pour les sessions d'aide instantanée"""
    # Récupérer le token depuis les query params
    token = request.args.get('token')
    
    if not token:
        return 'Token required', 401
    
    # Authentifier l'utilisateur
    user_info = get_user_from_token(token)
    if not user_info:
        return 'Invalid token', 401
    
    # Vérifier que c'est une connexion WebSocket
    ws = request.environ.get('wsgi.websocket')
    if not ws:
        return 'WebSocket connection required', 400
    
    room = str(help_request_id)
    
    # Accepter la connexion
    try:
        manager.connect(room, ws, user_info)
        
        # Annoncer la présence
        manager.broadcast(room, {
            'type': 'user_joined',
            'user': {
                'id': user_info['id'],
                'email': user_info['email'],
                'is_tutor': user_info['is_tutor']
            }
        }, skip=None)
        
        # Gérer les messages
        handle_websocket_message(ws, room, user_info)
        
    except WebSocketError:
        pass
    except Exception as e:
        print(f"[WS] Error in ws_instant_help: {e}")
    finally:
        manager.disconnect(room, ws)
    
    return ''

