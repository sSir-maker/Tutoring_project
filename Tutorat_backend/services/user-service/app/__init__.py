from flask import Flask
from flask_sqlalchemy import SQLAlchemy
import os

db = SQLAlchemy()

def run_migrations(app):
    """Ajoute les colonnes manquantes à la table users"""
    with app.app_context():
        from sqlalchemy import text
        
        # Liste des colonnes à ajouter avec leur type et valeur par défaut
        migrations = [
            ("is_active", "BOOLEAN DEFAULT TRUE"),
            ("is_tutor", "BOOLEAN DEFAULT FALSE"),
            ("google_id", "TEXT"),
            ("first_name", "TEXT"),
            ("last_name", "TEXT"),
            ("phone", "TEXT"),
            ("bio", "TEXT"),
            ("latitude", "FLOAT"),
            ("longitude", "FLOAT"),
            ("service_radius_km", "FLOAT DEFAULT 20.0"),
            ("is_on_duty", "BOOLEAN DEFAULT FALSE"),
            ("hourly_rate_cents", "INTEGER DEFAULT 2500"),
            ("next_exam_subject", "TEXT"),
            ("next_exam_date", "DATE"),
            ("rating_avg", "FLOAT DEFAULT 0.0"),
            ("rating_count", "INTEGER DEFAULT 0"),
            ("updated_at", "TIMESTAMP WITH TIME ZONE"),
        ]
        
        for col_name, col_def in migrations:
            try:
                db.session.execute(text(f"""
                    DO $$ 
                    BEGIN
                        IF NOT EXISTS (SELECT 1 FROM information_schema.columns 
                                       WHERE table_name = 'users' AND column_name = '{col_name}') THEN
                            ALTER TABLE users ADD COLUMN {col_name} {col_def};
                        END IF;
                    END $$;
                """))
                db.session.commit()
                print(f"[user-service] Migration: colonne '{col_name}' ajoutée/vérifiée")
            except Exception as e:
                print(f"[user-service] Migration '{col_name}': {e}")
                db.session.rollback()
        
        # Modifier hashed_password pour permettre NULL
        try:
            result = db.session.execute(text("""
                SELECT is_nullable 
                FROM information_schema.columns 
                WHERE table_name = 'users' AND column_name = 'hashed_password'
            """))
            row = result.fetchone()
            if row and row[0] == 'NO':
                db.session.execute(text("ALTER TABLE users ALTER COLUMN hashed_password DROP NOT NULL"))
                db.session.commit()
                print("[user-service] hashed_password peut maintenant être NULL")
        except Exception as e:
            db.session.rollback()
        
        print("[user-service] Migrations terminées avec succès")

def create_user_app():
    app = Flask(__name__)
    
    database_url = os.environ.get('DATABASE_URL') or 'postgresql://user:password@localhost:5432/tutorat_users'
    app.config['SQLALCHEMY_DATABASE_URI'] = database_url
    app.config['SQLALCHEMY_TRACK_MODIFICATIONS'] = False
    
    db.init_app(app)
    
    from . import models, routes
    
    with app.app_context():
        # Créer les tables si elles n'existent pas
        db.create_all()
    
    # Exécuter les migrations
    run_migrations(app)
    
    app.register_blueprint(routes.bp)
    
    return app
