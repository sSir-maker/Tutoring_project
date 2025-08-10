 # Définit les "schemas" de validation et de réponses de l'API (Pydantic)
# schemas.py

from pydantic import BaseModel, EmailStr
from typing import List, Optional, Any #gestion des matieres
#import datetime
from datetime import datetime
from datetime import time

#commentaire rajouter le 1er aout pour refaire la fonction matiere
# class UserBase(BaseModel):
#     email: EmailStr
#     is_tutor: bool

# class UserCreate(UserBase):
#     password: str | None = None  # Peut être None pour un compte Google
#     google_id: str | None = None # Ajouté pour l'inscription via Google

# class UserOut(UserBase):
#     id: int
#     is_active: bool
#     google_id: str | None = None

#     model_config = {
#     "from_attributes": True
# }

class Token(BaseModel):
    access_token: str
    token_type: str
#fin de gestion authentification

#Debut gestion ajout matiere
class SubjectBase(BaseModel):
    name: str

class SubjectCreate(SubjectBase):
    pass

class SubjectOut(SubjectBase):
    id: int
    model_config = {
    "from_attributes": True
}

class UserBase(BaseModel):
    email: EmailStr
    is_tutor: bool

class UserCreate(UserBase):
    password: Optional[str] = None
    google_id: Optional[str] = None
    subjects: Optional[List[int]] = None  # Liste d’IDs de matières pour les tuteurs
    latitude: Optional[float] = None
    longitude: Optional[float] = None

class UserOut(UserBase):
    id: int
    is_active: bool
    google_id: Optional[str] = None
    subjects: Optional[List[SubjectOut]] = None
    latitude: Optional[float] = None
    longitude: Optional[float] = None

    model_config = {
    "from_attributes": True
}

class Token(BaseModel):
    access_token: str
    token_type: str

#Demande d'aide de l'etudiant-geolocalisation
class HelpRequestCreate(BaseModel):
    subject_id: int
    description: Optional[str] = None
    latitude: Optional[float] = None
    longitude: Optional[float] = None

class HelpRequestOut(BaseModel):
    id: int
    student_id: int
    subject: SubjectOut
    description: Optional[str] = None
    created_at: datetime
    latitude: Optional[float] = None
    longitude: Optional[float] = None

    model_config = {
    "from_attributes": True
}

#gestion des disponibilites du tuteur
class AvailabilityBase(BaseModel):
    day_of_week: int
    start_time: time
    end_time: time
    is_online: Optional[bool] = True
    is_in_person: Optional[bool] = True

class AvailabilityCreate(AvailabilityBase):
    pass

class AvailabilityOut(AvailabilityBase):
    id: int
    tutor_id: int

    model_config = {
    "from_attributes": True
}

#Booking
class BookingCreate(BaseModel):
    tutor_id: int
    availability_id: int
    scheduled_for: datetime

class BookingOut(BaseModel):
    id: int
    student_id: int
    tutor_id: int
    availability_id: int
    scheduled_for: datetime
    status: str

    model_config = {
    "from_attributes": True
}

#Recherche des tuteurs et renvoie de reponse
class TutorSearchResultOut(BaseModel):
    tutor: UserOut   # Le schéma déjà existant du tuteur
    distance_km: float
    average_rating: Optional[float] = None  # Ajout de la note moyenne

    model_config = {
    "from_attributes": True
}

#Notation - Avis
class ReviewCreate(BaseModel):
    booking_id: int
    tutor_id: int
    rating: int  # 1 à 5
    comment: Optional[str] = None

class ReviewOut(BaseModel):
    id: int
    booking_id: int
    student_id: int
    tutor_id: int
    rating: int
    comment: Optional[str] = None
    created_at: datetime

    model_config = {
    "from_attributes": True
}


