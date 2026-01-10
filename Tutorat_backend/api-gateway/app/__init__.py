from flask import Flask, request
from flask_cors import CORS
from .core.config import Config


def create_app():
    app = Flask(__name__)
    app.config.from_object(Config)
    
    # Activer CORS pour permettre les requêtes du frontend
    CORS(app, resources={r"/*": {"origins": "*"}})
    
    # Import des routes
    from .main import bp as main_bp
    app.register_blueprint(main_bp)
    
    # Enregistrer les routes WebSocket
    from .websocket_proxy import register_websocket_routes
    register_websocket_routes(app)
    
    return app
