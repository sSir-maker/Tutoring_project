 # Gère la connexion à la base de données
# database.py

from sqlalchemy import create_engine
#from sqlalchemy.ext.declarative import declarative_base
from sqlalchemy.orm import sessionmaker

# Chemin de la base SQLite (fichier local tutorat.db à la racine du projet)
SQLALCHEMY_DATABASE_URL = "sqlite:///./tutorat.db"

# On crée le "moteur" de la base de données
engine = create_engine(
    SQLALCHEMY_DATABASE_URL, connect_args={"check_same_thread": False}
)

# SessionLocal : objet qui permettra d'interagir avec la BDD dans les autres fichiers
SessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=engine)

# Base : classe de base pour déclarer nos futurs modèles (tables)
#Base = declarative_base()
