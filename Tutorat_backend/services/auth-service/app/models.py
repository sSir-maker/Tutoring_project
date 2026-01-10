# models.py pour auth-service
from . import db
from sqlalchemy import Integer, Text, Boolean, DateTime
from sqlalchemy.sql import func
from werkzeug.security import generate_password_hash, check_password_hash


class User(db.Model):
    """Utilisateur pour l'authentification"""
    __tablename__ = 'users'
    
    id = db.Column(Integer, primary_key=True, autoincrement=True)
    email = db.Column(Text, unique=True, nullable=False, index=True)
    hashed_password = db.Column(Text, nullable=True)  # Peut être None pour Google OAuth
    
    # Statut
    is_active = db.Column(Boolean, default=True, nullable=False)
    is_tutor = db.Column(Boolean, default=False, nullable=False)
    
    # OAuth
    google_id = db.Column(Text, unique=True, nullable=True)
    
    # Profil basique
    first_name = db.Column(Text, nullable=True)
    last_name = db.Column(Text, nullable=True)
    
    # Timestamps
    created_at = db.Column(DateTime(timezone=True), nullable=False, server_default=func.now())
    last_login_at = db.Column(DateTime(timezone=True), nullable=True)
    
    def set_password(self, password: str):
        """Hash et stocke le mot de passe"""
        self.hashed_password = generate_password_hash(password)
    
    def check_password(self, password: str) -> bool:
        """Vérifie le mot de passe"""
        if not self.hashed_password:
            return False
        return check_password_hash(self.hashed_password, password)
    
    def to_dict(self):
        return {
            'id': self.id,
            'email': self.email,
            'is_active': bool(self.is_active) if self.is_active is not None else True,
            'is_tutor': bool(self.is_tutor) if self.is_tutor is not None else False,
            'google_id': self.google_id,
            'first_name': self.first_name,
            'last_name': self.last_name,
            'created_at': self.created_at.isoformat() if self.created_at else None,
            'last_login_at': self.last_login_at.isoformat() if self.last_login_at else None,
        }


class RefreshToken(db.Model):
    """Tokens de rafraîchissement pour les sessions longues"""
    __tablename__ = 'refresh_tokens'
    
    id = db.Column(Integer, primary_key=True, autoincrement=True)
    user_id = db.Column(Integer, db.ForeignKey('users.id', ondelete='CASCADE'), nullable=False)
    token = db.Column(Text, unique=True, nullable=False)
    
    # Métadonnées
    device_info = db.Column(Text, nullable=True)  # User-Agent ou info appareil
    ip_address = db.Column(Text, nullable=True)
    
    # Validité
    expires_at = db.Column(DateTime(timezone=True), nullable=False)
    revoked = db.Column(Boolean, default=False, nullable=False)
    revoked_at = db.Column(DateTime(timezone=True), nullable=True)
    
    # Timestamps
    created_at = db.Column(DateTime(timezone=True), nullable=False, server_default=func.now())
    last_used_at = db.Column(DateTime(timezone=True), nullable=True)
    
    user = db.relationship('User', backref='refresh_tokens')
    
    def to_dict(self):
        return {
            'id': self.id,
            'user_id': self.user_id,
            'device_info': self.device_info,
            'expires_at': self.expires_at.isoformat() if self.expires_at else None,
            'revoked': self.revoked,
            'created_at': self.created_at.isoformat() if self.created_at else None,
            'last_used_at': self.last_used_at.isoformat() if self.last_used_at else None,
        }
