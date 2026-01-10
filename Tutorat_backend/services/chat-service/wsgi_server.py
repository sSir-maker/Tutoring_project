# wsgi_server.py - Serveur WSGI avec support WebSocket
from gevent import pywsgi
from geventwebsocket.handler import WebSocketHandler
from app import create_chat_app

app = create_chat_app()

if __name__ == "__main__":
    server = pywsgi.WSGIServer(
        ('0.0.0.0', 5000),
        app,
        handler_class=WebSocketHandler
    )
    print("Chat service running on http://0.0.0.0:5000")
    server.serve_forever()

