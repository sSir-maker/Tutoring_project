# models.py pour user-service
from . import db
from sqlalchemy import BigInteger, Boolean, Numeric, Integer, Text, Float, DateTime, Date, CheckConstraint, UniqueConstraint, event
from sqlalchemy.sql import func
from datetime import datetime, timezone


class User(db.Model):
    __tablename__ = 'users'
    
    id = db.Column(BigInteger, primary_key=True, autoincrement=True)
    email = db.Column(Text, unique=True, nullable=False, index=True)
    hashed_password = db.Column(Text, nullable=True)  # Peut être None pour Google OAuth
    is_active = db.Column(Boolean, default=True, nullable=False)
    is_tutor = db.Column(Boolean, nullable=False, default=False)
    
    # OAuth / profil
    google_id = db.Column(Text, unique=True, nullable=True)
    first_name = db.Column(Text, nullable=True)
    last_name = db.Column(Text, nullable=True)
    phone = db.Column(Text, nullable=True)
    bio = db.Column(Text, nullable=True)
    
    # Localisation & préférences tuteur
    latitude = db.Column(Float, nullable=True)
    longitude = db.Column(Float, nullable=True)
    service_radius_km = db.Column(Float, nullable=True, default=20.0)
    is_on_duty = db.Column(Boolean, default=False, nullable=False)
    
    # Tarification
    hourly_rate_cents = db.Column(Integer, nullable=True)
    
    # Examens (facultatif côté étudiant)
    next_exam_subject = db.Column(Text, nullable=True)
    next_exam_date = db.Column(Date, nullable=True)
    
    # Statistiques
    rating_avg = db.Column(Numeric(3, 2), nullable=True)
    rating_count = db.Column(Integer, nullable=False, default=0)
    
    # Timestamps
    created_at = db.Column(DateTime(timezone=True), nullable=False, server_default=func.now())
    updated_at = db.Column(DateTime(timezone=True), nullable=False, server_default=func.now(), onupdate=func.now())
    
    # Relations
    devices = db.relationship('Device', backref='user', lazy=True, cascade='all, delete-orphan')
    availabilities = db.relationship('Availability', backref='tutor', lazy=True, cascade='all, delete-orphan')
    
    def to_dict(self, include_subjects=False):
        data = {
            'id': self.id,
            'email': self.email,
            'is_active': bool(self.is_active) if self.is_active is not None else True,
            'is_tutor': bool(self.is_tutor) if self.is_tutor is not None else False,
            'google_id': self.google_id,
            'first_name': self.first_name,
            'last_name': self.last_name,
            'phone': self.phone,
            'bio': self.bio,
            'latitude': float(self.latitude) if self.latitude is not None else None,
            'longitude': float(self.longitude) if self.longitude is not None else None,
            'service_radius_km': float(self.service_radius_km) if self.service_radius_km else None,
            'is_on_duty': bool(self.is_on_duty) if self.is_on_duty is not None else False,
            'hourly_rate_cents': self.hourly_rate_cents,
            'next_exam_subject': self.next_exam_subject,
            'next_exam_date': self.next_exam_date.isoformat() if self.next_exam_date else None,
            'rating_avg': float(self.rating_avg) if self.rating_avg else None,
            'rating_count': self.rating_count,
            'created_at': self.created_at.isoformat() if self.created_at else None,
            'updated_at': self.updated_at.isoformat() if self.updated_at else None
        }
        return data


class Device(db.Model):
    """Device tokens pour FCM (notifications push)"""
    __tablename__ = 'devices'
    
    id = db.Column(BigInteger, primary_key=True, autoincrement=True)
    user_id = db.Column(BigInteger, db.ForeignKey('users.id', ondelete='CASCADE'), nullable=False)
    token = db.Column(Text, nullable=False)
    platform = db.Column(Text, nullable=True)  # "ios" | "android" | "web"
    created_at = db.Column(DateTime(timezone=True), nullable=False, server_default=func.now())
    last_seen_at = db.Column(DateTime(timezone=True), nullable=False, server_default=func.now())
    
    __table_args__ = (
        CheckConstraint("platform IS NULL OR platform IN ('ios','android','web')", name='check_platform'),
        UniqueConstraint('user_id', 'token', name='unique_user_token')
    )
    
    def to_dict(self):
        return {
            'id': self.id,
            'user_id': self.user_id,
            'token': self.token,
            'platform': self.platform,
            'created_at': self.created_at.isoformat() if self.created_at else None,
            'last_seen_at': self.last_seen_at.isoformat() if self.last_seen_at else None
        }


class Availability(db.Model):
    """Disponibilités tuteur (planning hebdomadaire)"""
    __tablename__ = 'availabilities'
    
    id = db.Column(BigInteger, primary_key=True, autoincrement=True)
    tutor_id = db.Column(BigInteger, db.ForeignKey('users.id', ondelete='CASCADE'), nullable=False)
    day_of_week = db.Column(Integer, nullable=False)  # 0 = Lundi ... 6 = Dimanche
    start_time = db.Column(db.Time, nullable=False)
    end_time = db.Column(db.Time, nullable=False)
    is_online = db.Column(Boolean, default=True, nullable=False)
    is_in_person = db.Column(Boolean, default=True, nullable=False)
    created_at = db.Column(DateTime(timezone=True), nullable=False, server_default=func.now())
    
    __table_args__ = (
        CheckConstraint('day_of_week BETWEEN 0 AND 6', name='check_day_of_week'),
    )
    
    def to_dict(self):
        return {
            'id': self.id,
            'tutor_id': self.tutor_id,
            'day_of_week': self.day_of_week,
            'start_time': self.start_time.isoformat() if self.start_time else None,
            'end_time': self.end_time.isoformat() if self.end_time else None,
            'is_online': self.is_online,
            'is_in_person': self.is_in_person,
            'created_at': self.created_at.isoformat() if self.created_at else None,
        }


# Événement pour mettre à jour automatiquement updated_at
@event.listens_for(User, 'before_update', propagate=True)
def receive_before_update(mapper, connection, target):
    target.updated_at = datetime.now(timezone.utc)
