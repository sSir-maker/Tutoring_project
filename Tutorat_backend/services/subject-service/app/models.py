# models.py pour subject-service
from . import db
from sqlalchemy import BigInteger, Boolean, Integer, Text, Numeric, CheckConstraint, UniqueConstraint


class Subject(db.Model):
    """Matières enseignées"""
    __tablename__ = 'subjects'
    
    id = db.Column(BigInteger, primary_key=True, autoincrement=True)
    name = db.Column(Text, unique=True, nullable=False)
    difficulty = db.Column(Integer, nullable=False, default=1)  # 1-5
    demand_window_minutes = db.Column(Integer, nullable=False, default=60)
    level = db.Column(Text, nullable=True)  # Niveau optionnel (ex: "Secondaire", "Université")
    is_active = db.Column(Boolean, nullable=False, default=True)
    
    # Relation avec tutor_subjects
    tutor_subjects = db.relationship('TutorSubject', backref='subject', lazy=True, cascade='all, delete-orphan')
    
    def to_dict(self):
        return {
            'id': self.id,
            'name': self.name,
            'difficulty': self.difficulty,
            'demand_window_minutes': self.demand_window_minutes,
            'level': self.level,
            'is_active': self.is_active
        }


class TutorSubject(db.Model):
    """Table d'association tuteur <-> matière (many-to-many avec données supplémentaires)"""
    __tablename__ = 'tutor_subjects'
    
    id = db.Column(BigInteger, primary_key=True, autoincrement=True)
    tutor_id = db.Column(BigInteger, nullable=False, index=True)  # Référence vers users(id) dans user-service
    subject_id = db.Column(BigInteger, db.ForeignKey('subjects.id', ondelete='CASCADE'), nullable=False)
    proficiency = db.Column(Integer, nullable=False, default=3)  # 1-5 niveau de maîtrise
    price_per_min = db.Column(Numeric(8, 2), nullable=True)  # Prix personnalisé par minute
    is_active = db.Column(Boolean, nullable=False, default=True)
    
    __table_args__ = (
        CheckConstraint('proficiency BETWEEN 1 AND 5', name='check_proficiency'),
        UniqueConstraint('tutor_id', 'subject_id', name='unique_tutor_subject')
    )
    
    def to_dict(self):
        return {
            'id': self.id,
            'tutor_id': self.tutor_id,
            'subject_id': self.subject_id,
            'proficiency': self.proficiency,
            'price_per_min': float(self.price_per_min) if self.price_per_min else None,
            'is_active': self.is_active,
            'subject': self.subject.to_dict() if self.subject else None
        }
