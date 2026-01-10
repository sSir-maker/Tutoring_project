# websocket_handler.py - Gestionnaire WebSocket natif
import json
import os
import jwt
import requests
from typing import Dict, Set, Optional
from flask import request
from geventwebsocket import WebSocketError
from geventwebsocket.websocket import WebSocket

class ConnectionManager:
    """Gestionnaire de connexions WebSocket"""
    def __init__(self):
        # room_id (help_request_id) -> set(WebSocket)
        self.rooms: Dict[str, Set[WebSocket]] = {}
        self.user_websockets: Dict[WebSocket, dict] = {}  # ws -> user info

    def connect(self, room: str, websocket: WebSocket, user_info: dict):
        """Ajoute une connexion WebSocket à une room"""
        self.rooms.setdefault(room, set()).add(websocket)
        self.user_websockets[websocket] = user_info
        print(f"[WS] CONNECT user={user_info.get('id')} is_tutor={user_info.get('is_tutor')} room={room}")

    def disconnect(self, room: str, websocket: WebSocket):
        """Retire une connexion WebSocket d'une room"""
        if room in self.rooms and websocket in self.rooms[room]:
            self.rooms[room].remove(websocket)
            if not self.rooms[room]:
                del self.rooms[room]
        
        if websocket in self.user_websockets:
            user_info = self.user_websockets.pop(websocket)
            print(f"[WS] DISCONNECT user={user_info.get('id')} room={room}")

    def broadcast(self, room: str, message: dict, skip: Optional[WebSocket] = None):
        """Diffuse un message à toutes les connexions d'une room"""
        if room not in self.rooms:
            return
        
        data = json.dumps(message)
        dead = []
        
        for ws in list(self.rooms[room]):
            if skip is not None and ws is skip:
                continue
            try:
                if not ws.closed:
                    ws.send(data)
                else:
                    dead.append(ws)
            except (WebSocketError, Exception) as e:
                print(f"[WS] Error broadcasting to room {room}: {e}")
                dead.append(ws)
        
        # Nettoyer les connexions mortes
        for ws in dead:
            if room in self.rooms:
                self.disconnect(room, ws)

    def get_user_info(self, websocket: WebSocket) -> Optional[dict]:
        """Récupère les infos utilisateur d'une connexion"""
        return self.user_websockets.get(websocket)


manager = ConnectionManager()


def get_user_from_token(token: str) -> Optional[dict]:
    """Récupère l'utilisateur depuis le token JWT via user-service"""
    try:
        # Décoder le token JWT
        jwt_secret = os.environ.get('JWT_SECRET', 'dev-secret-change-me')
        jwt_algorithm = os.environ.get('JWT_ALG', 'HS256')
        
        payload = jwt.decode(token, jwt_secret, algorithms=[jwt_algorithm])
        user_id = payload.get('sub') or payload.get('identity')
        
        if not user_id:
            return None
        
        # Récupérer l'utilisateur depuis user-service
        user_service_url = os.environ.get('USER_SERVICE_URL', 'http://user-service:5000')
        try:
            response = requests.get(f'{user_service_url}/users/{user_id}', timeout=5)
            if response.status_code == 200:
                user_data = response.json()
                return {
                    'id': user_data.get('id'),
                    'email': user_data.get('email'),
                    'is_tutor': user_data.get('is_tutor', False),
                    'first_name': user_data.get('first_name'),
                    'last_name': user_data.get('last_name'),
                }
        except Exception as e:
            print(f"[WS] Error fetching user from user-service: {e}")
            return None
        
    except jwt.ExpiredSignatureError:
        print("[WS] Token expired")
        return None
    except jwt.InvalidTokenError:
        print("[WS] Invalid token")
        return None
    except Exception as e:
        print(f"[WS] Error decoding token: {e}")
        return None


def handle_websocket_message(websocket: WebSocket, room: str, user_info: dict):
    """Gère les messages WebSocket entrants"""
    try:
        while not websocket.closed:
            try:
                raw = websocket.receive()
                if not raw:
                    break
                
                msg = json.loads(raw)
                mtype = msg.get('type')
                
                # Chat messages
                if mtype == 'chat_message' or mtype == 'chat_text':
                    text = (msg.get('text') or '').strip()
                    if text:
                        manager.broadcast(room, {
                            'type': 'chat_text',
                            'from': {'id': user_info['id'], 'is_tutor': user_info['is_tutor']},
                            'text': text,
                        }, skip=websocket)
                
                elif mtype == 'chat_image':
                    url = msg.get('url')
                    if url:
                        manager.broadcast(room, {
                            'type': 'chat_image',
                            'from': {'id': user_info['id'], 'is_tutor': user_info['is_tutor']},
                            'url': url,
                        }, skip=websocket)
                
                # Présence / statut
                elif mtype == 'join':
                    role = msg.get('role', 'student')
                    manager.broadcast(room, {
                        'type': 'user_joined',
                        'user': {
                            'id': user_info['id'],
                            'email': user_info['email'],
                            'is_tutor': user_info['is_tutor'],
                            'role': role
                        }
                    }, skip=websocket)
                
                elif mtype == 'tutor_joined':
                    print(f"[WS] tutor_joined by user={user_info['id']} room={room}")
                    manager.broadcast(room, {
                        'type': 'tutor_joined',
                        'tutor_id': user_info['id']
                    }, skip=None)
                
                elif mtype == 'session_start' or mtype == 'start':
                    manager.broadcast(room, {
                        'type': 'start',
                        'by': user_info['id']
                    }, skip=None)
                
                elif mtype == 'session_end' or mtype == 'end':
                    manager.broadcast(room, {
                        'type': 'end',
                        'by': user_info['id']
                    }, skip=None)
                
                # WebRTC signalling
                elif mtype == 'webrtc_offer':
                    manager.broadcast(room, {
                        'type': 'webrtc_offer',
                        'from': {'id': user_info['id']},
                        'sdp': msg.get('sdp')
                    }, skip=websocket)
                
                elif mtype == 'webrtc_answer':
                    manager.broadcast(room, {
                        'type': 'webrtc_answer',
                        'from': {'id': user_info['id']},
                        'sdp': msg.get('sdp')
                    }, skip=websocket)
                
                elif mtype == 'webrtc_ice':
                    manager.broadcast(room, {
                        'type': 'webrtc_ice',
                        'from': {'id': user_info['id']},
                        'candidate': msg.get('candidate')
                    }, skip=websocket)
                
                # Billing ready
                elif mtype == 'billing_ready':
                    manager.broadcast(room, {
                        'type': 'billing_ready',
                        'booking_id': msg.get('booking_id'),
                        'client_secret': msg.get('client_secret'),
                    }, skip=websocket)
                
            except json.JSONDecodeError:
                continue
            except WebSocketError:
                break
            except Exception as e:
                print(f"[WS] Error handling message: {e}")
                continue
                
    except Exception as e:
        print(f"[WS] Error in handle_websocket_message: {e}")
    finally:
        manager.disconnect(room, websocket)
        manager.broadcast(room, {
            'type': 'user_left',
            'user_id': user_info['id']
        }, skip=None)

