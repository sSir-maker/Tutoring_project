# Définit les tables de la base de données (structure des données)
# models.py

from sqlalchemy import Column, Integer, String, Boolean
#from database import Base
#gestion des matieres
from sqlalchemy import Table, ForeignKey
from sqlalchemy.orm import relationship
#Demande d'aide de l'etudiant-geolocalisation
from sqlalchemy import DateTime, Float, ForeignKey
from datetime import datetime
from sqlalchemy import Time, Date
from sqlalchemy import Text
from sqlalchemy.ext.declarative import declarative_base


Base = declarative_base()
#debut gestion matiere
# Table d'association tuteur-matière (many-to-many)
tutor_subject_association = Table(
    'tutor_subject',
    Base.metadata,
    Column('tutor_id', Integer, ForeignKey('users.id')),
    Column('subject_id', Integer, ForeignKey('subjects.id'))
)


class User(Base):
    __tablename__ = "users"   # Le nom de la table dans la BDD
    __table_args__ = {'extend_existing': True}

    id = Column(Integer, primary_key=True, index=True)
    email = Column(String, unique=True, index=True, nullable=False)
    hashed_password = Column(String, nullable=True) # mot de passe crypte. Peut être NULL si compte Google only
    is_active = Column(Boolean, default=True) # si le compte est actif
    is_tutor = Column(Boolean, default=False)  # True = tuteur, False = étudiant
    google_id = Column(String, unique=True, nullable=True)  # Pour identifier l’utilisateur Google
    latitude = Column(Float, nullable=True)
    longitude = Column(Float, nullable=True)
    first_name = Column(String, nullable=True)   # <— nouveau
    last_name  = Column(String, nullable=True)
    next_exam_subject = Column(String, nullable=True)  # "Algèbre" etc.
    next_exam_date = Column(Date, nullable=True)
    service_radius_km = Column(Float, nullable=True, default=20.0)  # rayon préféré du tuteur
    is_on_duty = Column(Boolean, default=False)   # <-- AJOUT : tuteur en service (style Uber)
    bio = Column(Text, nullable=True)                 # <— AJOUT
    hourly_rate_cents = Column(Integer, nullable=True)  # <— AJOUT

    

    subjects = relationship(
        "Subject",
        secondary=tutor_subject_association,
        back_populates="tutors"
    )
#fin gestion authentification


class Subject(Base):
    __tablename__ = "subjects"
    id = Column(Integer, primary_key=True, index=True)
    name = Column(String, unique=True, nullable=False)
    difficulty = Column(Integer, nullable=False, server_default="1")  # 1 (facile) → 5 (très difficile)
    demand_window_minutes = Column(Integer, nullable=False, server_default="60") # <— AJOUT
    # relation inverse avec User
    tutors = relationship(
        "User",
        secondary=tutor_subject_association,
        back_populates="subjects"
    )

    # Ajout de la relation vers les matières enseignées
    #subjects = relationship(
    #    "Subject",
   #     secondary=tutor_subject_association,
   #     back_populates="tutors"
    #)
#Demande d'aide de l'etudiant-geolocalisation
class HelpRequest(Base):
    __tablename__ = "help_requests"
    id = Column(Integer, primary_key=True, index=True)
    student_id = Column(Integer, ForeignKey("users.id"), nullable=False)
    subject_id = Column(Integer, ForeignKey("subjects.id"), nullable=False)
    description = Column(String, nullable=True)
    created_at = Column(DateTime, default=datetime.utcnow)
    latitude = Column(Float, nullable=True)
    longitude = Column(Float, nullable=True)
    objective = Column(String, nullable=True)     # ex: "Comprendre un concept"
    duration_min = Column(Integer, nullable=True) # 5/15/30/60
    budget_cents = Column(Integer, nullable=True) # ex: 1500 = 15.00 $
    mode = Column(String, nullable=True) # "online"|"in_person"|"hybrid"
    
    # Relations
    student = relationship("User", foreign_keys=[student_id])
    subject = relationship("Subject")

#Gestion des disponibilites
class Availability(Base):
    __tablename__ = "availabilities"
    id = Column(Integer, primary_key=True, index=True)
    tutor_id = Column(Integer, ForeignKey("users.id"), nullable=False)
    day_of_week = Column(Integer, nullable=False)  # 0 = Lundi, 6 = Dimanche
    start_time = Column(Time, nullable=False)
    end_time = Column(Time, nullable=False)
    is_online = Column(Boolean, default=True)
    is_in_person = Column(Boolean, default=True)

    tutor = relationship("User", backref="availabilities")

#Reservation par l'etudiant
class Booking(Base):
    __tablename__ = "bookings"
    id = Column(Integer, primary_key=True, index=True)
    student_id = Column(Integer, ForeignKey("users.id"), nullable=False)
    tutor_id = Column(Integer, ForeignKey("users.id"), nullable=False)
    availability_id = Column(Integer, ForeignKey("availabilities.id"), nullable=False)
    scheduled_for = Column(DateTime, nullable=False)  # Date/heure de la séance réservée
    status = Column(String, default="pending")  # "pending", "confirmed", "completed", "cancelled"
    booked_hourly_cents = Column(Integer, nullable=True)

    payment_intent_id = Column(String, nullable=True)  # <— AJOUT
    paid_at = Column(DateTime, nullable=True)          # <— AJOUT

    # PRICING
    currency = Column(String, default="cad")
    quoted_price_cents = Column(Integer, nullable=True)   # estimation côté création
    surge_multiplier = Column(Float, nullable=True)
    final_price_cents = Column(Integer, nullable=True)    # peut = quoted au départ
    tutor_payout_cents = Column(Integer, nullable=True)
    platform_fee_cents = Column(Integer, nullable=True)

    student = relationship("User", foreign_keys=[student_id])
    tutor = relationship("User", foreign_keys=[tutor_id])
    availability = relationship("Availability")

#Notation - Avis
class Review(Base):
    __tablename__ = "reviews"
    id = Column(Integer, primary_key=True, index=True)
    booking_id = Column(Integer, ForeignKey("bookings.id"), nullable=False)
    student_id = Column(Integer, ForeignKey("users.id"), nullable=False)
    tutor_id = Column(Integer, ForeignKey("users.id"), nullable=False)
    rating = Column(Integer, nullable=False)  # Note sur 5, par exemple
    comment = Column(Text, nullable=True)
    created_at = Column(DateTime, default=datetime.utcnow)

    booking = relationship("Booking")
    student = relationship("User", foreign_keys=[student_id])
    tutor = relationship("User", foreign_keys=[tutor_id])

# Enregistrements de jetons FCM
class DeviceToken(Base):
    __tablename__ = "device_tokens"
    id = Column(Integer, primary_key=True)
    user_id = Column(Integer, ForeignKey("users.id"), nullable=False)
    token = Column(String, nullable=False, unique=True)
    platform = Column(String, nullable=True)  # "ios" | "android" | "web"
