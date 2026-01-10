from flask import Flask
from flask_sqlalchemy import SQLAlchemy
from flask_jwt_extended import JWTManager
import os

db = SQLAlchemy()
jwt = JWTManager()

def create_auth_app():
    app = Flask(__name__)
    
    # Configuration
    app.config['SQLALCHEMY_DATABASE_URI'] = 'sqlite:///auth.db'
    # Utiliser JWT_SECRET depuis les variables d'environnement (doit correspondre à api-gateway)
    app.config['JWT_SECRET_KEY'] = os.environ.get('JWT_SECRET', 'dev-secret-change-me')
    app.config['SQLALCHEMY_TRACK_MODIFICATIONS'] = False
    app.config['USER_SERVICE_URL'] = os.environ.get('USER_SERVICE_URL', 'http://user-service:5000')
    app.config['SUBJECT_SERVICE_URL'] = os.environ.get('SUBJECT_SERVICE_URL', 'http://subject-service:5000')
    
    # Initialisation des extensions
    db.init_app(app)
    jwt.init_app(app)

    from . import models, routes

    with app.app_context():
        db.create_all()
    
    app.register_blueprint(routes.bp)
    
    return app