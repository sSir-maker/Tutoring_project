# websocket_proxy.py - Proxy WebSocket pour l'API Gateway
import json
import os
import gevent
from flask import request, Response
from geventwebsocket import WebSocketError
from geventwebsocket.websocket import WebSocket
from websocket import create_connection, WebSocketConnectionClosedException
from .core.config import Config


def proxy_websocket(path: str, request_obj):
    """
    Proxy une connexion WebSocket vers le service approprié.
    Crée un pont bidirectionnel entre le client et le service backend.
    """
    # Vérifier que c'est une connexion WebSocket
    client_ws = request_obj.environ.get('wsgi.websocket')
    if not client_ws:
        return Response('WebSocket connection required', status=400)
    
    # Déterminer le service cible
    if path.startswith('ws/instant-help/'):
        service_url = Config.CHAT_SERVICE_URL.replace('http://', 'ws://').replace('https://', 'wss://')
        service_path = path
    else:
        try:
            client_ws.close()
        except:
            pass
        return Response('Unknown WebSocket path', status=404)
    
    # Récupérer le token depuis les query params
    token = request_obj.args.get('token')
    if not token:
        try:
            client_ws.send(json.dumps({'error': 'Token required'}))
            client_ws.close()
        except:
            pass
        return Response('Token required', status=401)
    
    # Construire l'URL du service backend avec le token
    target_url = f"{service_url}/{service_path}?token={token}"
    print(f"[WS Proxy] Connecting to {target_url}")
    
    backend_ws = None
    
    try:
        # Créer une connexion WebSocket vers le service backend
        backend_ws = create_connection(target_url, timeout=10)
        print(f"[WS Proxy] Connected to backend")
        
        # Créer deux greenlets pour le proxy bidirectionnel
        def client_to_backend():
            """Forward messages from client to backend"""
            try:
                while not client_ws.closed:
                    msg = client_ws.receive()
                    if msg is None:
                        break
                    backend_ws.send(msg)
            except (WebSocketError, WebSocketConnectionClosedException):
                pass
            except Exception as e:
                print(f"[WS Proxy] client_to_backend error: {e}")
            finally:
                try:
                    backend_ws.close()
                except:
                    pass
        
        def backend_to_client():
            """Forward messages from backend to client"""
            try:
                while True:
                    msg = backend_ws.recv()
                    if msg is None:
                        break
                    if not client_ws.closed:
                        client_ws.send(msg)
            except (WebSocketError, WebSocketConnectionClosedException):
                pass
            except Exception as e:
                print(f"[WS Proxy] backend_to_client error: {e}")
            finally:
                try:
                    client_ws.close()
                except:
                    pass
        
        # Lancer les deux greenlets
        g1 = gevent.spawn(client_to_backend)
        g2 = gevent.spawn(backend_to_client)
        
        # Attendre que l'un des deux se termine
        gevent.joinall([g1, g2], raise_error=False)
        
    except Exception as e:
        print(f"[WS Proxy] Error: {e}")
        try:
            client_ws.send(json.dumps({'error': f'Proxy error: {str(e)}'}))
        except:
            pass
    finally:
        # Nettoyer les connexions
        if backend_ws:
            try:
                backend_ws.close()
            except:
                pass
        try:
            client_ws.close()
        except:
            pass
    
    return Response('', status=200)


def register_websocket_routes(app):
    """Enregistre les routes WebSocket dans l'application Flask"""
    
    @app.route('/ws/instant-help/<help_request_id>')
    def ws_instant_help_proxy(help_request_id):
        """Proxy WebSocket pour les sessions d'aide instantanée"""
        return proxy_websocket(f'ws/instant-help/{help_request_id}', request)
    
    @app.route('/ws/<path:subpath>')
    def ws_generic_proxy(subpath):
        """Proxy WebSocket générique pour les autres routes"""
        return proxy_websocket(f'ws/{subpath}', request)
