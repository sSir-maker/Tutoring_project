 # Point d'entrée de l'application FastAPI
print("hello hello")
# main.py

from fastapi import FastAPI, Depends, HTTPException, status
from sqlalchemy.orm import Session
from database import SessionLocal, engine
from models import Base
import models, schemas, crud, auth
from auth import create_access_token
import auth
from pydantic import BaseModel

from fastapi import Body  # Ajoute l'import si tu ne l'as pas déjà
from fastapi.security import OAuth2PasswordRequestForm
from fastapi import Depends #protection des token
#from typing import List #gestion de matiere

from datetime import time
from typing import List, Optional

# 1. Création automatique des tables à partir des modèles (au premier lancement)
Base.metadata.create_all(bind=engine)

# 2. Création de l’application FastAPI
app = FastAPI()

# 3. Fonction utilitaire pour obtenir une session de base de données à chaque requête
def get_db():
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()

#supprimer pour gerer l'inscription individuelle des tuteurs et des etudiants
# 4. Route d'inscription (POST /register)
# @app.post("/register", response_model=schemas.UserOut)
# def register(user: schemas.UserCreate, db: Session = Depends(get_db)):
#     db_user = crud.get_user_by_email(db, user.email)
#     if db_user:
#         raise HTTPException(status_code=400, detail="Email déjà enregistré")
#     return crud.create_user(db, user)

class ProfileUpdate(BaseModel):
    first_name: Optional[str] = None
    last_name: Optional[str] = None

@app.put("/me/profile", response_model=schemas.UserOut)
def update_profile(
    p: ProfileUpdate,
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db)
):
    if p.first_name is not None: current_user.first_name = p.first_name
    if p.last_name is not None: current_user.last_name = p.last_name
    db.commit(); db.refresh(current_user)
    return current_user


@app.post("/register/student", response_model=schemas.UserOut, status_code=201)
def register_student(body: schemas.StudentRegister, db: Session = Depends(get_db)):
    if crud.get_user_by_email(db, body.email):
        raise HTTPException(status_code=400, detail="Email déjà utilisé")
    uc = schemas.UserCreate(
        email=body.email,
        password=body.password,
        is_tutor=False,
        first_name=body.first_name,
        last_name=body.last_name,
    )
    user = crud.create_user(db, uc)
    return user


@app.post("/register/tutor", response_model=schemas.UserOut, status_code=201)
def register_tutor(body: schemas.TutorRegister, db: Session = Depends(get_db)):
    if crud.get_user_by_email(db, body.email):
        raise HTTPException(status_code=400, detail="Email déjà utilisé")
    if not body.subjects:
        raise HTTPException(status_code=422, detail="La liste des matières est obligatoire pour un tuteur.")
    uc = schemas.UserCreate(
        email=body.email,
        password=body.password,
        is_tutor=True,
        subjects=body.subjects,
        first_name=body.first_name,
        last_name=body.last_name,
    )
    user = crud.create_user(db, uc)
    return user


# 5. Route de connexion (POST /login)
@app.post("/login", response_model=schemas.Token)
def login(form_data: OAuth2PasswordRequestForm = Depends(), db: Session = Depends(get_db)):
    user = crud.authenticate_user(db, form_data.username, form_data.password)
    if not user:
        raise HTTPException(status_code=401, detail="Email ou mot de passe invalide")
    access_token = auth.create_access_token(data={"sub": user.email})
    return {"access_token": access_token, "token_type": "bearer"}
#Ajout gestion google
@app.post("/google-login", response_model=schemas.Token)
def google_login(
    token: str = Body(..., embed=True),
    db: Session = Depends(get_db)
):
    # 1. Vérifier la validité du token Google
    idinfo = auth.verify_google_token(token)
    if not idinfo:
        raise HTTPException(status_code=401, detail="Token Google invalide")

    email = idinfo.get("email")
    google_id = idinfo.get("sub")

    # 2. Cherche l'utilisateur existant (par google_id OU par email, si tu préfères lier les comptes)
    user = crud.get_user_by_google_id(db, google_id)
    if not user:
        # Si pas trouvé, crée l'utilisateur (tu peux enrichir avec d'autres infos Google si besoin)
        from schemas import UserCreate  # évite une boucle d'import
        user_in = UserCreate(
            email=email,
            password=None,
            google_id=google_id,
            is_tutor=False  # Par défaut, à toi de voir comment le frontend gère ce champ
        )
        user = crud.create_user(db, user_in)

    # 3. Génère le JWT "maison"
    access_token = auth.create_access_token(data={"sub": user.email})
    return {"access_token": access_token, "token_type": "bearer"}
#protection
@app.get("/me", response_model=schemas.UserOut)
def read_current_user(current_user: models.User = Depends(auth.get_current_user)):
    return current_user
current_user: models.User = Depends(auth.get_current_user) #rajouter en dernier
#Fin de la gestion de protection tokens

#debut gestion matiere
@app.post("/subjects/", response_model=schemas.SubjectOut)
def create_subject(subject: schemas.SubjectCreate, db: Session = Depends(get_db)):
    db_subject = crud.get_subject_by_name(db, subject.name)
    if db_subject:
        raise HTTPException(status_code=400, detail="La matière existe déjà")
    return crud.create_subject(db, subject)

@app.get("/subjects/", response_model=List[schemas.SubjectOut])
def list_subjects(db: Session = Depends(get_db)):
    return db.query(models.Subject).all()

@app.post("/tutors/{tutor_id}/subjects", response_model=schemas.UserOut)
def assign_subjects_to_tutor(
    tutor_id: int, 
    subject_ids: List[int], 
    db: Session = Depends(get_db)
):
    user = db.query(models.User).filter(models.User.id == tutor_id, models.User.is_tutor == True).first()
    if not user:
        raise HTTPException(status_code=404, detail="Tuteur non trouvé")
    return crud.add_subjects_to_tutor(db, user, subject_ids)

#choix des cours
@app.post("/help-requests/", response_model=schemas.HelpRequestOut)
def create_help_request(
    help_request: schemas.HelpRequestCreate,
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db)
):
    if not current_user or current_user.is_tutor:
        raise HTTPException(status_code=403, detail="Seuls les étudiants peuvent faire une demande d'aide")
    return crud.create_help_request(db, current_user.id, help_request)

@app.get("/help-requests/", response_model=List[schemas.HelpRequestOut])
def list_help_requests(subject_id: int = None, db: Session = Depends(get_db)):
    return crud.get_help_requests(db, subject_id)

#geolocalisation
class LocationUpdate(BaseModel):
    latitude: float
    longitude: float

@app.put("/me/location", response_model=schemas.UserOut)
def update_location(
    location: LocationUpdate,
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db)
):
    return crud.update_user_location(db, current_user, location.latitude, location.longitude)

#route de mise a jour de l'examen
@app.put("/me/next-exam", response_model=schemas.UserOut)
def set_next_exam(
    body: schemas.NextExamUpdate,
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db)
):
    current_user.next_exam_subject = body.subject
    current_user.next_exam_date = body.date
    db.commit(); db.refresh(current_user)
    return current_user

#Gestion des disponibilites
@app.post("/tutors/{tutor_id}/availabilities/", response_model=schemas.AvailabilityOut)
def add_availability(
    tutor_id: int,
    availability: schemas.AvailabilityCreate,
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db)
):
    # Vérifie que c’est le bon tuteur (ou un admin dans un vrai projet)
    if not current_user.is_tutor or current_user.id != tutor_id:
        raise HTTPException(status_code=403, detail="Non autorisé")
    return crud.create_availability(db, tutor_id, availability)

@app.get("/tutors/{tutor_id}/availabilities/", response_model=List[schemas.AvailabilityOut])
def list_tutor_availabilities(
    tutor_id: int, db: Session = Depends(get_db)
):
    return crud.get_tutor_availabilities(db, tutor_id)

#Booking
@app.post("/bookings/", response_model=schemas.BookingOut)
def create_booking(
    booking: schemas.BookingCreate,
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db)
):
    if current_user.is_tutor:
        raise HTTPException(status_code=403, detail="Un tuteur ne peut pas réserver une séance")
    return crud.create_booking(db, current_user.id, booking)

@app.get("/bookings/me", response_model=List[schemas.BookingOut])
def get_my_bookings(
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db)
):
    return crud.get_bookings_for_user(db, current_user.id, is_tutor=current_user.is_tutor)

#Recherche des tuteurs par matiere
@app.get("/tutors/search", response_model=List[schemas.UserOut])
def search_tutors_by_subject(
    subject_id: int,
    db: Session = Depends(get_db)
):
    # On filtre les users tuteurs qui enseignent la matière demandée
    tutors = db.query(models.User).filter(
        models.User.is_tutor == True,
        models.User.subjects.any(models.Subject.id == subject_id)
    ).all()
    return tutors

#Recherche par geolocalisation avancee

# @app.get("/tutors/search-by-location", response_model=List[schemas.UserOut])
# def search_tutors_by_subject_and_location(
#     subject_id: int,
#     latitude: float,
#     longitude: float,
#     max_distance_km: float = 20,  # Rayon de recherche par défaut
#     db: Session = Depends(get_db)
# ):
#     # Filtre les tuteurs qui enseignent la matière demandée et qui ont une position enregistrée
#     tutors = db.query(models.User).filter(
#         models.User.is_tutor == True,
#         models.User.subjects.any(models.Subject.id == subject_id),
#         models.User.latitude.isnot(None),
#         models.User.longitude.isnot(None)
#     ).all()

#     # Filtrer par distance géographique
#     filtered_tutors = []
#     for tutor in tutors:
#         distance = crud.haversine(latitude, longitude, tutor.latitude, tutor.longitude)
#         if distance <= max_distance_km:
#             filtered_tutors.append(tutor)
#     return filtered_tutors

#Recherche par geolocalisation avancee
# @app.get("/tutors/advanced-search", response_model=List[schemas.UserOut])
# def advanced_search_tutors(
#     subject_id: int,
#     latitude: float,
#     longitude: float,
#     max_distance_km: float = 20,
#     desired_day_of_week: Optional[int] = None,
#     desired_start_time: Optional[time] = None,
#     desired_end_time: Optional[time] = None,
#     db: Session = Depends(get_db)
# ):
#     tutors = db.query(models.User).filter(
#         models.User.is_tutor == True,
#         models.User.subjects.any(models.Subject.id == subject_id),
#         models.User.latitude.isnot(None),
#         models.User.longitude.isnot(None)
#     ).all()

#     # 1. Filtrage géographique
#     filtered_tutors = []
#     for tutor in tutors:
#         distance = crud.haversine(latitude, longitude, tutor.latitude, tutor.longitude)
#         if distance <= max_distance_km:
#             # 2. Filtrage de disponibilité (si demandé)
#             if desired_day_of_week is not None and desired_start_time and desired_end_time:
#                 is_available = any(
#                     avail.day_of_week == desired_day_of_week and
#                     avail.start_time <= desired_start_time and
#                     avail.end_time >= desired_end_time
#                     for avail in tutor.availabilities
#                 )
#                 if is_available:
#                     filtered_tutors.append(tutor)
#             else:
#                 # Si pas de filtre horaire, on garde le tuteur
#                 filtered_tutors.append(tutor)
#     return filtered_tutors
#La fonction prend en compte le tri
@app.get("/tutors/advanced-search", response_model=List[schemas.TutorSearchResultOut])
def advanced_search_tutors(
    subject_id: int,
    latitude: float,
    longitude: float,
    max_distance_km: float = 20,
    desired_day_of_week: Optional[int] = None,
    desired_start_time: Optional[time] = None,
    desired_end_time: Optional[time] = None,
    db: Session = Depends(get_db)
):
    tutors = db.query(models.User).filter(
        models.User.is_tutor == True,
        models.User.subjects.any(models.Subject.id == subject_id),
        models.User.latitude.isnot(None),
        models.User.longitude.isnot(None)
    ).all()

    results = []
    for tutor in tutors:
        distance = crud.haversine(latitude, longitude, tutor.latitude, tutor.longitude)
        if distance <= max_distance_km:
            # Filtre la disponibilité si demandée
            if desired_day_of_week is not None and desired_start_time and desired_end_time:
                is_available = any(
                    avail.day_of_week == desired_day_of_week and
                    avail.start_time <= desired_start_time and
                    avail.end_time >= desired_end_time
                    for avail in tutor.availabilities
                )
                if not is_available:
                    continue  # Passe au tuteur suivant si indisponible

            avg_rating = crud.get_tutor_average_rating(db, tutor.id) #fonction de tri
            results.append(
                schemas.TutorSearchResultOut(
                    tutor=tutor,
                    distance_km=round(distance, 2),
                    average_rating=avg_rating
                )
            )
 # Tri d’abord par note (décroissant), puis par distance (croissant)
    results.sort(
        key=lambda res: (
            res.average_rating if res.average_rating is not None else 0,
            -res.distance_km  # On met le moins loin d'abord, donc "-" pour inverser l'ordre
        ),
        reverse=True
    )
    return results

#avis - notation
@app.post("/reviews/", response_model=schemas.ReviewOut)
def post_review(
    review: schemas.ReviewCreate,
    current_user: models.User = Depends(auth.get_current_user),
    db: Session = Depends(get_db)
):
    if current_user.is_tutor:
        raise HTTPException(status_code=403, detail="Seuls les étudiants peuvent laisser un avis")
    try:
        return crud.create_review(db, current_user.id, review)
    except Exception as e:
        raise HTTPException(status_code=400, detail=str(e))

@app.get("/tutors/{tutor_id}/reviews", response_model=List[schemas.ReviewOut])
def list_tutor_reviews(
    tutor_id: int,
    db: Session = Depends(get_db)
):
    return crud.get_reviews_for_tutor(db, tutor_id)
