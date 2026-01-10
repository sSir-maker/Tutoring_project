# migrate_db.py - Script de migration pour ajouter les colonnes manquantes
import os
from app import create_user_app, db
from sqlalchemy import text

def migrate_database():
    """Ajoute les colonnes google_id et service_radius_km si elles n'existent pas"""
    app = create_user_app()
    
    with app.app_context():
        try:
            # Vérifier et ajouter google_id
            try:
                db.session.execute(text("SELECT google_id FROM users LIMIT 1"))
                print("✓ Colonne google_id existe déjà")
            except Exception:
                print("→ Ajout de la colonne google_id...")
                db.session.execute(text("ALTER TABLE users ADD COLUMN google_id TEXT UNIQUE"))
                db.session.commit()
                print("✓ Colonne google_id ajoutée")
            
            # Vérifier et ajouter service_radius_km
            try:
                db.session.execute(text("SELECT service_radius_km FROM users LIMIT 1"))
                print("✓ Colonne service_radius_km existe déjà")
            except Exception:
                print("→ Ajout de la colonne service_radius_km...")
                db.session.execute(text("ALTER TABLE users ADD COLUMN service_radius_km FLOAT DEFAULT 20.0"))
                db.session.commit()
                print("✓ Colonne service_radius_km ajoutée")
            
            # Vérifier et modifier hashed_password pour permettre NULL (pour Google OAuth)
            try:
                db.session.execute(text("SELECT hashed_password FROM users WHERE hashed_password IS NULL LIMIT 1"))
                print("✓ Colonne hashed_password peut déjà être NULL")
            except Exception:
                print("→ Modification de hashed_password pour permettre NULL...")
                db.session.execute(text("ALTER TABLE users ALTER COLUMN hashed_password DROP NOT NULL"))
                db.session.commit()
                print("✓ Colonne hashed_password peut maintenant être NULL")
            
            print("\n✅ Migration terminée avec succès!")
            
        except Exception as e:
            print(f"❌ Erreur lors de la migration: {e}")
            db.session.rollback()
            raise

if __name__ == '__main__':
    migrate_database()

