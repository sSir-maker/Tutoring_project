-- Migration SQL pour ajouter les colonnes manquantes à la table users
-- À exécuter dans le conteneur PostgreSQL si la migration automatique ne fonctionne pas

-- Ajouter google_id si elle n'existe pas
DO $$ 
BEGIN
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns 
                   WHERE table_name = 'users' AND column_name = 'google_id') THEN
        ALTER TABLE users ADD COLUMN google_id TEXT;
        CREATE UNIQUE INDEX IF NOT EXISTS users_google_id_key ON users(google_id) WHERE google_id IS NOT NULL;
    END IF;
END $$;

-- Ajouter service_radius_km si elle n'existe pas
DO $$ 
BEGIN
    IF NOT EXISTS (SELECT 1 FROM information_schema.columns 
                   WHERE table_name = 'users' AND column_name = 'service_radius_km') THEN
        ALTER TABLE users ADD COLUMN service_radius_km FLOAT DEFAULT 20.0;
    END IF;
END $$;

-- Modifier hashed_password pour permettre NULL
DO $$ 
BEGIN
    IF EXISTS (SELECT 1 FROM information_schema.columns 
               WHERE table_name = 'users' AND column_name = 'hashed_password' AND is_nullable = 'NO') THEN
        ALTER TABLE users ALTER COLUMN hashed_password DROP NOT NULL;
    END IF;
END $$;

