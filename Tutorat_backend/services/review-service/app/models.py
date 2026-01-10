# models.py pour review-service
from . import db
from sqlalchemy import BigInteger, Integer, Text, DateTime, CheckConstraint, UniqueConstraint


class Review(db.Model):
    """Avis et notes des sessions de tutorat"""
    __tablename__ = 'reviews'

    id = db.Column(BigInteger, primary_key=True, autoincrement=True)
    booking_id = db.Column(BigInteger, nullable=False, index=True)
    
    # Utilisateurs impliqués
    student_id = db.Column(BigInteger, nullable=False, index=True)  # Celui qui laisse l'avis (from_user)
    tutor_id = db.Column(BigInteger, nullable=False, index=True)    # Celui qui reçoit l'avis (to_user)
    
    # Note et commentaire
    rating = db.Column(Integer, nullable=False)  # 1 à 5 étoiles
    comment = db.Column(Text, nullable=True)
    
    # Timestamp
    created_at = db.Column(DateTime(timezone=True), nullable=False, server_default=db.func.now())

    __table_args__ = (
        CheckConstraint('rating BETWEEN 1 AND 5', name='check_review_rating'),
        UniqueConstraint('booking_id', 'student_id', name='unique_booking_student_review'),
    )

    def to_dict(self):
        return {
            'id': self.id,
            'booking_id': self.booking_id,
            'student_id': self.student_id,
            'tutor_id': self.tutor_id,
            'rating': self.rating,
            'comment': self.comment,
            'created_at': self.created_at.isoformat() if self.created_at else None,
        }


class TutorRating(db.Model):
    """Statistiques de notation agrégées par tuteur (cache)"""
    __tablename__ = 'tutor_ratings'
    
    tutor_id = db.Column(BigInteger, primary_key=True)
    average_rating = db.Column(db.Numeric(3, 2), nullable=False, default=0)
    total_reviews = db.Column(Integer, nullable=False, default=0)
    rating_1_count = db.Column(Integer, nullable=False, default=0)
    rating_2_count = db.Column(Integer, nullable=False, default=0)
    rating_3_count = db.Column(Integer, nullable=False, default=0)
    rating_4_count = db.Column(Integer, nullable=False, default=0)
    rating_5_count = db.Column(Integer, nullable=False, default=0)
    updated_at = db.Column(DateTime(timezone=True), nullable=False, server_default=db.func.now())
    
    def to_dict(self):
        return {
            'tutor_id': self.tutor_id,
            'average_rating': float(self.average_rating) if self.average_rating else 0,
            'total_reviews': self.total_reviews,
            'rating_distribution': {
                1: self.rating_1_count,
                2: self.rating_2_count,
                3: self.rating_3_count,
                4: self.rating_4_count,
                5: self.rating_5_count,
            },
            'updated_at': self.updated_at.isoformat() if self.updated_at else None,
        }
