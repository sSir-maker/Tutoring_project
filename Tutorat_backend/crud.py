# Les fonctions qui gèrent la logique métier (création/lecture/modif)
# crud.py

from sqlalchemy.orm import Session
from models import Availability, Booking, User, Subject
from schemas import AvailabilityCreate, BookingCreate, ReviewCreate, UserCreate, SubjectCreate
from passlib.context import CryptContext

from schemas import HelpRequestCreate
from models import HelpRequest
from math import radians, sin, cos, sqrt, atan2

# Pour le hash de mot de passe (jamais stocker les mdp en clair)
pwd_context = CryptContext(schemes=["bcrypt"], deprecated="auto")

def get_user_by_email(db: Session, email: str):
    """Recherche un user par email"""
    return db.query(User).filter(User.email == email).first()

def get_user_by_google_id(db: Session, google_id: str):
    """Recherche un user par identifiant Google"""
    return db.query(User).filter(User.google_id == google_id).first()

# def create_user(db: Session, user: UserCreate):
#     """Crée un user, local ou via Google"""
#     if user.google_id:
#         # Si google_id est fourni => compte Google
#         db_user = User(
#             email=user.email,
#             google_id=user.google_id,
#             is_tutor=user.is_tutor,
#             hashed_password=None,  # Pas de mot de passe pour compte Google only
#             first_name=user.first_name,      # <— nouveaux
#             last_name=user.last_name
#         )
#     else:
#         # Compte classique
#         hashed_password = pwd_context.hash(user.password)
#         db_user = User(
#             email=user.email,
#             hashed_password=hashed_password,
#             is_tutor=user.is_tutor
#         )
#     db.add(db_user)
#     db.commit()
#     db.refresh(db_user)
#     # Ajout le 1er aout. Associer les matières au tuteur après création
#     if user.is_tutor and user.subjects:
#         db_user.subjects = [db.query(Subject).get(subj_id) for subj_id in user.subjects]
#         db.commit()
#         db.refresh(db_user)
#     return db_user

def authenticate_user(db: Session, email: str, password: str):
    """Vérifie l'email et le mot de passe pour login classique"""
    user = get_user_by_email(db, email)
    if not user or not user.hashed_password:
        return None
    if not pwd_context.verify(password, user.hashed_password):
        return None
    return user
#Fin authentification

#Debut gestion matiere
def get_subject_by_name(db: Session, name: str):
    return db.query(Subject).filter(Subject.name == name).first()

def get_subject(db: Session, subject_id: int):
    return db.query(Subject).filter(Subject.id == subject_id).first()

def create_subject(db: Session, subject: SubjectCreate):
    db_subject = Subject(name=subject.name)
    db.add(db_subject)
    db.commit()
    db.refresh(db_subject)
    return db_subject

def add_subjects_to_tutor(db: Session, user: User, subject_ids: list):
    """Assigne des matières à un tuteur"""
    user.subjects = [get_subject(db, subject_id) for subject_id in subject_ids]
    db.commit()
    db.refresh(user)
    return user

# Mise à jour de create_user pour prendre en compte les sujets à l’inscription
def create_user(db: Session, user: UserCreate):
    if user.google_id:
        db_user = User(
            email=user.email,
            google_id=user.google_id,
            is_tutor=user.is_tutor,
            hashed_password=None,
            first_name=user.first_name,      # <— nouveaux
            last_name=user.last_name
        )
    else:
        from passlib.context import CryptContext
        pwd_context = CryptContext(schemes=["bcrypt"], deprecated="auto")
        hashed_password = pwd_context.hash(user.password)
        db_user = User(
            email=user.email,
            hashed_password=hashed_password,
            is_tutor=user.is_tutor,
            first_name=user.first_name,
            last_name=user.last_name
        )
    db.add(db_user)
    db.commit()
    db.refresh(db_user)
    # Si le user est tuteur et a des subjects, on les associe
    if user.is_tutor and user.subjects:
        add_subjects_to_tutor(db, db_user, user.subjects)
    return db_user

#Demande d'aide de l'etudiant-geolocalisation
def create_help_request(db: Session, student_id: int, help_request: HelpRequestCreate):
    db_request = HelpRequest(
        student_id=student_id,
        subject_id=help_request.subject_id,
        description=help_request.description,
        latitude=help_request.latitude,
        longitude=help_request.longitude,
        objective=help_request.objective,          # <— nouveaux
        duration_min=help_request.duration_min,
        budget_cents=help_request.budget_cents,
        mode=help_request.mode
    )
    db.add(db_request)
    db.commit()
    db.refresh(db_request)
    return db_request

def get_help_requests(db: Session, subject_id: int = None):
    query = db.query(HelpRequest)
    if subject_id:
        query = query.filter(HelpRequest.subject_id == subject_id)
    return query.all()
#geolocalisation
def update_user_location(db: Session, user: User, latitude: float, longitude: float):
    user.latitude = latitude
    user.longitude = longitude
    db.commit()
    db.refresh(user)
    return user

#gestion des disponibilites du tuteur
def create_availability(db: Session, tutor_id: int, availability: AvailabilityCreate):
    db_avail = Availability(
        tutor_id=tutor_id,
        day_of_week=availability.day_of_week,
        start_time=availability.start_time,
        end_time=availability.end_time,
        is_online=availability.is_online,
        is_in_person=availability.is_in_person
    )
    db.add(db_avail)
    db.commit()
    db.refresh(db_avail)
    return db_avail

#Booking
def get_tutor_availabilities(db: Session, tutor_id: int):
    return db.query(Availability).filter(Availability.tutor_id == tutor_id).all()

def create_booking(db: Session, student_id: int, booking: BookingCreate):
    db_booking = Booking(
        student_id=student_id,
        tutor_id=booking.tutor_id,
        availability_id=booking.availability_id,
        scheduled_for=booking.scheduled_for,
        status="pending"
    )
    db.add(db_booking)
    db.commit()
    db.refresh(db_booking)
    return db_booking

def get_bookings_for_user(db: Session, user_id: int, is_tutor: bool = False):
    if is_tutor:
        return db.query(Booking).filter(Booking.tutor_id == user_id).all()
    else:
        return db.query(Booking).filter(Booking.student_id == user_id).all()
#Fonction calcul de distance
def haversine(lat1, lon1, lat2, lon2):
    """Renvoie la distance en kilomètres entre deux points latitude/longitude (formule de Haversine)"""
    R = 6371  # Rayon de la Terre en km
    dlat = radians(lat2 - lat1)
    dlon = radians(lon2 - lon1)
    a = sin(dlat / 2)**2 + cos(radians(lat1)) * cos(radians(lat2)) * sin(dlon / 2)**2
    c = 2 * atan2(sqrt(a), sqrt(1 - a))
    return R * c

#Fonction avis-notation
def create_review(db: Session, student_id: int, review: ReviewCreate):
    # Vérifier que le booking existe, appartient à l'étudiant, n'a pas déjà un avis, etc.
    from models import Booking
    booking = db.query(Booking).filter(Booking.id == review.booking_id, Booking.student_id == student_id).first()
    if not booking:
        raise Exception("Séance introuvable ou non autorisée")
    # Optionnel : empêcher de déposer plusieurs avis pour la même séance
    from models import Review
    existing_review = db.query(Review).filter(Review.booking_id == review.booking_id).first()
    if existing_review:
        raise Exception("Un avis existe déjà pour cette séance")
    db_review = Review(
        booking_id=review.booking_id,
        student_id=student_id,
        tutor_id=review.tutor_id,
        rating=review.rating,
        comment=review.comment
    )
    db.add(db_review)
    db.commit()
    db.refresh(db_review)
    return db_review

def get_reviews_for_tutor(db: Session, tutor_id: int):
    from models import Review
    return db.query(Review).filter(Review.tutor_id == tutor_id).all()

#calcul de la moyenne des avis

def get_tutor_average_rating(db: Session, tutor_id: int) -> float:
    from models import Review
    reviews = db.query(Review).filter(Review.tutor_id == tutor_id).all()
    if not reviews:
        return None  # Aucun avis pour ce tuteur
    avg = sum(r.rating for r in reviews) / len(reviews)
    return round(avg, 2)
