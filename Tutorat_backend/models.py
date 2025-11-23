# models.py
# Définit les tables de la base de données (structure des données)

from datetime import datetime

from sqlalchemy import (
    Column, Integer, String, Boolean, Float, DateTime, Date, Time, Text,
    Table, ForeignKey, case
)
from sqlalchemy.ext.declarative import declarative_base
from sqlalchemy.ext.hybrid import hybrid_property
from sqlalchemy.orm import relationship
from sqlalchemy import func  # pour lower/replace dans les expressions SQL

Base = declarative_base()

# ------------------------------------------------------------
# Table d'association tuteur <-> matière (many-to-many)
# ------------------------------------------------------------
tutor_subject_association = Table(
    'tutor_subject',
    Base.metadata,
    Column('tutor_id', Integer, ForeignKey('users.id')),
    Column('subject_id', Integer, ForeignKey('subjects.id')),
)

# ------------------------------------------------------------
# Users
# ------------------------------------------------------------
class User(Base):
    __tablename__ = "users"
    __table_args__ = {'extend_existing': True}

    id = Column(Integer, primary_key=True, index=True)
    email = Column(String, unique=True, index=True, nullable=False)
    hashed_password = Column(String, nullable=True)
    is_active = Column(Boolean, default=True)
    is_tutor = Column(Boolean, default=False)

    # OAuth / profil
    google_id = Column(String, unique=True, nullable=True)
    first_name = Column(String, nullable=True)
    last_name  = Column(String, nullable=True)
    bio = Column(Text, nullable=True)

    # Localisation & préférences tuteur
    latitude = Column(Float, nullable=True)
    longitude = Column(Float, nullable=True)
    service_radius_km = Column(Float, nullable=True, default=20.0)
    is_on_duty = Column(Boolean, default=False)

    # Tarification
    hourly_rate_cents = Column(Integer, nullable=True)

    # Examens (facultatif côté étudiant)
    next_exam_subject = Column(String, nullable=True)
    next_exam_date = Column(Date, nullable=True)

    # Matières enseignées (many-to-many)
    subjects = relationship(
        "Subject",
        secondary=tutor_subject_association,
        back_populates="tutors",
    )

# ------------------------------------------------------------
# Subjects
# ------------------------------------------------------------
class Subject(Base):
    __tablename__ = "subjects"

    id = Column(Integer, primary_key=True, index=True)
    name = Column(String, unique=True, nullable=False)
    difficulty = Column(Integer, nullable=False, server_default="1")
    demand_window_minutes = Column(Integer, nullable=False, server_default="60")

    tutors = relationship(
        "User",
        secondary=tutor_subject_association,
        back_populates="subjects",
    )

# ------------------------------------------------------------
# Help Requests (demandes d'aide)
# ------------------------------------------------------------
INSTANT_OBJECTIVES = {
    'Aide express', 'Entraide', 'instant', 'aide_express', 'entraide'
}

class HelpRequest(Base):
    __tablename__ = "help_requests"

    id = Column(Integer, primary_key=True, index=True)
    student_id = Column(Integer, ForeignKey("users.id"), nullable=False)
    subject_id = Column(Integer, ForeignKey("subjects.id"), nullable=False)
    description = Column(String, nullable=True)
    created_at = Column(DateTime, default=datetime.utcnow)

    latitude = Column(Float, nullable=True)
    longitude = Column(Float, nullable=True)
    objective = Column(String, nullable=True)
    duration_min = Column(Integer, nullable=True)
    budget_cents = Column(Integer, nullable=True)
    mode = Column(String, nullable=True)

    # ✅ colonnes instantané (réelles, assignables)
    is_instant = Column(Boolean, default=False, nullable=False)
    status = Column(String, default="searching", nullable=False)  # "searching"|"accepted"|...
    accepted_tutor_id = Column(Integer, ForeignKey("users.id"), nullable=True)
    accepted_at = Column(DateTime, nullable=True)

    student = relationship("User", foreign_keys=[student_id])
    subject = relationship("Subject")
    accepted_tutor = relationship("User", foreign_keys=[accepted_tutor_id])

    # --- Propriété calculée parallèle (ne masque pas la colonne) ---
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

# ------------------------------------------------------------
# Disponibilités tuteur (planning)
# ------------------------------------------------------------
class Availability(Base):
    __tablename__ = "availabilities"

    id = Column(Integer, primary_key=True, index=True)
    tutor_id = Column(Integer, ForeignKey("users.id"), nullable=False)
    day_of_week = Column(Integer, nullable=False)  # 0 = Lundi ... 6 = Dimanche
    start_time = Column(Time, nullable=False)
    end_time = Column(Time, nullable=False)
    is_online = Column(Boolean, default=True)
    is_in_person = Column(Boolean, default=True)

    tutor = relationship("User", backref="availabilities")

# ------------------------------------------------------------
# Bookings (réservations)
# ------------------------------------------------------------
class Booking(Base):
    __tablename__ = "bookings"

    id = Column(Integer, primary_key=True, index=True)
    student_id = Column(Integer, ForeignKey("users.id"), nullable=False)
    tutor_id = Column(Integer, ForeignKey("users.id"), nullable=False)
    availability_id = Column(Integer, ForeignKey("availabilities.id"), nullable=False)

    scheduled_for = Column(DateTime, nullable=False)
    status = Column(String, default="pending")
    booked_hourly_cents = Column(Integer, nullable=True)

    # Paiement
    payment_intent_id = Column(String, nullable=True)
    paid_at = Column(DateTime, nullable=True)

    # Pricing
    currency = Column(String, default="cad")
    quoted_price_cents = Column(Integer, nullable=True)
    surge_multiplier = Column(Float, nullable=True)
    final_price_cents = Column(Integer, nullable=True)
    tutor_payout_cents = Column(Integer, nullable=True)
    platform_fee_cents = Column(Integer, nullable=True)

    student = relationship("User", foreign_keys=[student_id])
    tutor = relationship("User", foreign_keys=[tutor_id])
    availability = relationship("Availability")

# ------------------------------------------------------------
# Reviews (notes/avis)
# ------------------------------------------------------------
class Review(Base):
    __tablename__ = "reviews"

    id = Column(Integer, primary_key=True, index=True)
    booking_id = Column(Integer, ForeignKey("bookings.id"), nullable=False)
    student_id = Column(Integer, ForeignKey("users.id"), nullable=False)
    tutor_id = Column(Integer, ForeignKey("users.id"), nullable=False)
    rating = Column(Integer, nullable=False)  # 1..5
    comment = Column(Text, nullable=True)
    created_at = Column(DateTime, default=datetime.utcnow)

    booking = relationship("Booking")
    student = relationship("User", foreign_keys=[student_id])
    tutor = relationship("User", foreign_keys=[tutor_id])

# ------------------------------------------------------------
# Device tokens (FCM)
# ------------------------------------------------------------
class DeviceToken(Base):
    __tablename__ = "device_tokens"

    id = Column(Integer, primary_key=True)
    user_id = Column(Integer, ForeignKey("users.id"), nullable=False)
    token = Column(String, nullable=False, unique=True)
    platform = Column(String, nullable=True)  # "ios" | "android" | "web"
