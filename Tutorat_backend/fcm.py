# fcm.py
import os
import json
import requests
from typing import Optional
from google.oauth2 import service_account
from google.auth.transport.requests import Request
from dotenv import load_dotenv

# Charge .env si présent (sans conséquence si déjà chargé ailleurs)
load_dotenv()

_SCOPES = ["https://www.googleapis.com/auth/firebase.messaging"]

_credentials = None  # lazy init à la première utilisation
_project_id: Optional[str] = None

def _ensure_init():
    """Initialise les credentials et le project_id à la première utilisation."""
    global _credentials, _project_id

    if _project_id is None:
        _project_id = os.getenv("FIREBASE_PROJECT_ID", "").strip()
        if not _project_id:
            raise RuntimeError("FIREBASE_PROJECT_ID manquant (mets-le dans .env)")

    if _credentials is None:
        cred_path = os.getenv("GOOGLE_APPLICATION_CREDENTIALS", "").strip()
        if not cred_path:
            raise RuntimeError(
                "GOOGLE_APPLICATION_CREDENTIALS manquant (mets le chemin du JSON service account dans .env)"
            )
        if not os.path.exists(cred_path):
            raise FileNotFoundError(f"Fichier de clé de service introuvable: {cred_path}")

        _credentials = service_account.Credentials.from_service_account_file(
            cred_path, scopes=_SCOPES
        )

def _access_token() -> str:
    _ensure_init()
    assert _credentials is not None
    _credentials.refresh(Request())
    return _credentials.token

def send_to_token(token: str, title: str, body: str, data: dict | None = None):
    _ensure_init()
    url = f"https://fcm.googleapis.com/v1/projects/{_project_id}/messages:send"
    headers = {
        "Authorization": f"Bearer {_access_token()}",
        "Content-Type": "application/json; UTF-8",
    }
    message = {
        "message": {
            "token": token,
            "notification": {"title": title, "body": body},
            "data": data or {},
            "android": {"priority": "HIGH"},
            "apns": {"headers": {"apns-priority": "10"}},
        }
    }
    r = requests.post(url, headers=headers, json=message, timeout=10)
    r.raise_for_status()
    return r.json()

def send_to_tokens(tokens: list[str], title: str, body: str, data: dict | None = None):
    results = []
    for t in tokens:
        try:
            results.append(send_to_token(t, title, body, data))
        except Exception as e:
            results.append({"token": t, "error": str(e)})
    return results
