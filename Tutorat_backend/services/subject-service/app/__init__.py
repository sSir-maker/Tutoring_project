from flask import Flask
from flask_sqlalchemy import SQLAlchemy
from sqlalchemy import text
import os

db = SQLAlchemy()

def run_migrations(app):
    """Ajoute les colonnes manquantes à la table subjects"""
    with app.app_context():
        try:
            # Vérifier et ajouter les colonnes manquantes à subjects
            migrations = [
                ("difficulty", "ALTER TABLE subjects ADD COLUMN IF NOT EXISTS difficulty INTEGER DEFAULT 1"),
                ("demand_window_minutes", "ALTER TABLE subjects ADD COLUMN IF NOT EXISTS demand_window_minutes INTEGER DEFAULT 60"),
                ("level", "ALTER TABLE subjects ADD COLUMN IF NOT EXISTS level TEXT"),
                ("is_active", "ALTER TABLE subjects ADD COLUMN IF NOT EXISTS is_active BOOLEAN DEFAULT TRUE"),
            ]
            
            for col_name, sql in migrations:
                try:
                    db.session.execute(text(sql))
                    print(f"[subject-service] Migration: colonne '{col_name}' ajoutée/vérifiée")
                except Exception as e:
                    print(f"[subject-service] Migration '{col_name}': {e}")
            
            db.session.commit()
            print("[subject-service] Migrations terminées avec succès")
        except Exception as e:
            print(f"[subject-service] Erreur lors des migrations: {e}")
            db.session.rollback()

def create_subject_app():
    app = Flask(__name__)
    
    # Configuration de la base de données PostgreSQL
    database_url = os.environ.get('DATABASE_URL') or 'postgresql://user:password@localhost:5432/tutorat_subjects'
    app.config['SQLALCHEMY_DATABASE_URI'] = database_url
    app.config['SQLALCHEMY_TRACK_MODIFICATIONS'] = False
    
    # Initialisation des extensions
    db.init_app(app)

    from . import models, routes

    with app.app_context():
        db.create_all()
    
    # Exécuter les migrations
    run_migrations(app)
    
    app.register_blueprint(routes.bp)
    
    return app

