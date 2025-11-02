# auth.py — Auth JWT unifiée (signature + 'sub' = user.id)
import os
from datetime import datetime, timedelta
from typing import Optional

from fastapi import Depends, HTTPException, status
from fastapi.security import OAuth2PasswordBearer
from jose import JWTError, jwt
from sqlalchemy.orm import Session

# --- Chargement settings (robuste local/package) ---
try:
    from settings import JWT_SECRET, JWT_ALG
except ModuleNotFoundError:
    from Tutorat_backend.settings import JWT_SECRET, JWT_ALG  # pragma: no cover

# Fallback env pour dev si non fournis par settings
JWT_SECRET = os.getenv("JWT_SECRET", JWT_SECRET if "JWT_SECRET" in globals() else "dev_insecure_secret")
JWT_ALG = os.getenv("JWT_ALG", JWT_ALG if "JWT_ALG" in globals() else "HS256")

# --- Infra DB / modèles ---
from database import SessionLocal
from models import User

ACCESS_TOKEN_EXPIRE_MINUTES = 60

oauth2_scheme = OAuth2PasswordBearer(tokenUrl="login")

def get_db():
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()


def create_access_token(data: dict, expires_delta: Optional[timedelta] = None) -> str:
    """
    Signe un JWT avec JWT_SECRET/JWT_ALG.
    ATTENTION: 'data' doit contenir 'sub' = str(user.id)
    """
    to_encode = data.copy()
    expire = datetime.utcnow() + (expires_delta or timedelta(minutes=ACCESS_TOKEN_EXPIRE_MINUTES))
    to_encode.update({"exp": expire})
    encoded_jwt = jwt.encode(to_encode, JWT_SECRET, algorithm=JWT_ALG)
    return encoded_jwt


def get_current_user(token: str = Depends(oauth2_scheme), db: Session = Depends(get_db)) -> User:
    credentials_exc = HTTPException(
        status_code=status.HTTP_401_UNAUTHORIZED,
        detail="Could not validate credentials",
        headers={"WWW-Authenticate": "Bearer"},
    )
    try:
        payload = jwt.decode(token, JWT_SECRET, algorithms=[JWT_ALG])
        sub = payload.get("sub")
        if sub is None:
            raise credentials_exc
        try:
            user_id = int(sub)
        except Exception:
            raise credentials_exc
        user = db.get(User, user_id)
        if not user:
            raise credentials_exc
        return user
    except JWTError:
        raise credentials_exc


# --- (optionnel) Google Sign-In vérification ---
from google.oauth2 import id_token
from google.auth.transport import requests as google_requests

GOOGLE_CLIENT_ID = os.getenv("GOOGLE_CLIENT_ID", "CHANGE_ME")

def verify_google_token(token: str):
    try:
        idinfo = id_token.verify_oauth2_token(
            token, google_requests.Request(), GOOGLE_CLIENT_ID
        )
        return idinfo  # contient 'sub', 'email', etc.
    except Exception:
        return None
