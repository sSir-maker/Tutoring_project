# models.py pour matching-service
from . import db
from sqlalchemy import BigInteger, Text, Numeric, Boolean, DateTime, Integer, CheckConstraint, case
from sqlalchemy.ext.hybrid import hybrid_property
from sqlalchemy import func
from datetime import datetime


# Objectifs considérés comme "instantanés"
INSTANT_OBJECTIVES = {'Aide express', 'Entraide', 'instant', 'aide_express', 'entraide'}


class HelpRequest(db.Model):
    """Demandes d'aide des étudiants"""
    __tablename__ = 'help_requests'

    id = db.Column(BigInteger, primary_key=True, autoincrement=True)
    student_id = db.Column(BigInteger, nullable=False, index=True)
    subject_id = db.Column(BigInteger, nullable=False, index=True)
    description = db.Column(Text, nullable=True)
    objective = db.Column(Text, nullable=True)  # "Aide express", "Entraide", etc.
    mode = db.Column(Text, nullable=True)  # "online" | "in_person" | "hybrid"
    
    # Localisation
    latitude = db.Column(db.Float, nullable=True)
    longitude = db.Column(db.Float, nullable=True)
    
    # Paramètres de la demande
    duration_min = db.Column(Integer, nullable=True)
    budget_cents = db.Column(Integer, nullable=True)
    
    # Statut instantané
    is_instant = db.Column(Boolean, default=False, nullable=False)
    status = db.Column(Text, nullable=False, default='pending')
    # Status possibles: pending, searching, notified, matched, accepted, active, completed, canceled, expired
    
    # Tuteur accepté
    accepted_tutor_id = db.Column(BigInteger, nullable=True)
    accepted_at = db.Column(DateTime(timezone=True), nullable=True)
    
    # Timestamps
    created_at = db.Column(DateTime(timezone=True), nullable=False, server_default=db.func.now())
    expires_at = db.Column(DateTime(timezone=True), nullable=True)

    __table_args__ = (
        CheckConstraint(
            "mode IS NULL OR mode IN ('online','in_person','hybrid')",
            name='check_help_request_mode'
        ),
        CheckConstraint(
            "status IN ('pending','searching','notified','matched','accepted','active','completed','canceled','expired')",
            name='check_help_request_status'
        ),
    )

    # Relation avec les matches
    matches = db.relationship(
        'HelpRequestMatch',
        backref='help_request',
        lazy=True,
        cascade='all, delete-orphan'
    )

    # Propriété calculée pour déterminer si c'est une demande instantanée
    @hybrid_property
    def is_instant_calc(self) -> bool:
        obj = (self.objective or "").strip().lower().replace('_', ' ')
        return obj in {'aide express', 'entraide', 'instant'}

    @is_instant_calc.expression
    def is_instant_calc(cls):
        # SQL: normalise en lower + remplace '_' par ' ' puis teste l'appartenance
        norm = func.replace(func.lower(cls.objective), '_', ' ')
        return case(
            (norm.in_(('aide express', 'entraide', 'instant')), True),
            else_=False,
        )

    def to_dict(self, include_matches: bool = False, include_subject: dict = None):
        data = {
            'id': self.id,
            'student_id': self.student_id,
            'subject_id': self.subject_id,
            'description': self.description,
            'objective': self.objective,
            'mode': self.mode,
            'latitude': self.latitude,
            'longitude': self.longitude,
            'duration_min': self.duration_min,
            'budget_cents': self.budget_cents,
            'is_instant': self.is_instant,
            'status': self.status,
            'accepted_tutor_id': self.accepted_tutor_id,
            'accepted_at': self.accepted_at.isoformat() if self.accepted_at else None,
            'created_at': self.created_at.isoformat() if self.created_at else None,
            'expires_at': self.expires_at.isoformat() if self.expires_at else None,
        }
        if include_subject:
            data['subject'] = include_subject
        if include_matches:
            data['matches'] = [match.to_dict() for match in self.matches]
        return data


class HelpRequestMatch(db.Model):
    """Matches entre demandes d'aide et tuteurs"""
    __tablename__ = 'help_request_matches'

    id = db.Column(BigInteger, primary_key=True, autoincrement=True)
    help_request_id = db.Column(BigInteger, db.ForeignKey('help_requests.id', ondelete='CASCADE'), nullable=False)
    tutor_id = db.Column(BigInteger, nullable=False, index=True)
    
    # Scores de matching
    distance_km = db.Column(Numeric(10, 3), nullable=True)
    skill_score = db.Column(Numeric(5, 2), nullable=True)
    global_score = db.Column(Numeric(8, 3), nullable=True)
    
    # Statut du match
    status = db.Column(Text, nullable=False, default='notified')
    # Status possibles: notified, accepted, declined, timeout
    
    # Timestamps
    notified_at = db.Column(DateTime(timezone=True), nullable=True)
    decision_at = db.Column(DateTime(timezone=True), nullable=True)

    __table_args__ = (
        CheckConstraint(
            "status IN ('notified','accepted','declined','timeout')",
            name='check_help_request_match_status'
        ),
    )

    def to_dict(self):
        return {
            'id': self.id,
            'help_request_id': self.help_request_id,
            'tutor_id': self.tutor_id,
            'distance_km': float(self.distance_km) if self.distance_km is not None else None,
            'skill_score': float(self.skill_score) if self.skill_score is not None else None,
            'global_score': float(self.global_score) if self.global_score is not None else None,
            'status': self.status,
            'notified_at': self.notified_at.isoformat() if self.notified_at else None,
            'decision_at': self.decision_at.isoformat() if self.decision_at else None,
        }
