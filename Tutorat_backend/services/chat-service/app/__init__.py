from flask import Flask
from flask_sqlalchemy import SQLAlchemy
import os

db = SQLAlchemy()

def create_chat_app():
    app = Flask(__name__)

    database_url = os.environ.get('DATABASE_URL') or 'postgresql://user:password@localhost:5432/tutorat_chat'
    app.config['SQLALCHEMY_DATABASE_URI'] = database_url
    app.config['SQLALCHEMY_TRACK_MODIFICATIONS'] = False

    db.init_app(app)

    from . import models, routes, websocket_routes

    with app.app_context():
        db.create_all()

    app.register_blueprint(routes.bp)
    app.register_blueprint(websocket_routes.bp)

    return app

