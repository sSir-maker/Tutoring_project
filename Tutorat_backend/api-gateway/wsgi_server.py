# wsgi_server.py - Serveur WSGI avec support WebSocket pour l'API Gateway
from gevent import monkey
monkey.patch_all()

from gevent.pywsgi import WSGIServer
from geventwebsocket.handler import WebSocketHandler
from app import create_app

app = create_app()

if __name__ == "__main__":
    server = WSGIServer(
        ('0.0.0.0', 8000),
        app,
        handler_class=WebSocketHandler
    )
    print("API Gateway running on http://0.0.0.0:8000 (with WebSocket support)")
    server.serve_forever()

