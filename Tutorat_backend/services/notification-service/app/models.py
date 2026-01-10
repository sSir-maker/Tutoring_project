# models.py pour notification-service
from . import db
from sqlalchemy import BigInteger, Integer, Text, Boolean, DateTime, CheckConstraint, UniqueConstraint


class Notification(db.Model):
    """Notifications utilisateur"""
    __tablename__ = 'notifications'
    
    id = db.Column(BigInteger, primary_key=True, autoincrement=True)
    user_id = db.Column(BigInteger, nullable=False, index=True)
    
    # Contenu
    title = db.Column(Text, nullable=False)
    message = db.Column(Text, nullable=False)
    type = db.Column(Text, nullable=True)  # "help_request", "booking", "payment", "system", etc.
    
    # Données additionnelles (JSON sérialisé)
    data = db.Column(Text, nullable=True)  # JSON string avec données supplémentaires
    
    # Statut
    read = db.Column(Boolean, default=False, nullable=False)
    read_at = db.Column(DateTime(timezone=True), nullable=True)
    
    # Timestamps
    created_at = db.Column(DateTime(timezone=True), nullable=False, server_default=db.func.now())
    
    def to_dict(self):
        import json
        return {
            'id': self.id,
            'user_id': self.user_id,
            'title': self.title,
            'message': self.message,
            'type': self.type,
            'data': json.loads(self.data) if self.data else None,
            'read': self.read,
            'read_at': self.read_at.isoformat() if self.read_at else None,
            'created_at': self.created_at.isoformat() if self.created_at else None,
        }


class DeviceToken(db.Model):
    """Tokens FCM pour les notifications push"""
    __tablename__ = 'device_tokens'
    
    id = db.Column(BigInteger, primary_key=True, autoincrement=True)
    user_id = db.Column(BigInteger, nullable=False, index=True)
    token = db.Column(Text, nullable=False)
    platform = db.Column(Text, nullable=True)  # "ios" | "android" | "web"
    
    # Métadonnées
    device_name = db.Column(Text, nullable=True)
    app_version = db.Column(Text, nullable=True)
    
    # Statut
    is_active = db.Column(Boolean, default=True, nullable=False)
    last_used_at = db.Column(DateTime(timezone=True), nullable=True)
    
    # Timestamps
    created_at = db.Column(DateTime(timezone=True), nullable=False, server_default=db.func.now())
    updated_at = db.Column(DateTime(timezone=True), nullable=False, server_default=db.func.now())
    
    __table_args__ = (
        CheckConstraint("platform IS NULL OR platform IN ('ios','android','web')", name='check_device_platform'),
        UniqueConstraint('token', name='unique_device_token'),
    )
    
    def to_dict(self):
        return {
            'id': self.id,
            'user_id': self.user_id,
            'token': self.token,
            'platform': self.platform,
            'device_name': self.device_name,
            'app_version': self.app_version,
            'is_active': self.is_active,
            'last_used_at': self.last_used_at.isoformat() if self.last_used_at else None,
            'created_at': self.created_at.isoformat() if self.created_at else None,
            'updated_at': self.updated_at.isoformat() if self.updated_at else None,
        }
