# schemas.py pour auth-service
from pydantic import BaseModel, EmailStr, Field
from typing import Optional, List


# ---------- Auth Tokens ----------
class Token(BaseModel):
    access_token: str
    token_type: str = "bearer"
    expires_in: int = 3600  # secondes
    refresh_token: Optional[str] = None


class RefreshTokenIn(BaseModel):
    refresh_token: str


# ---------- Login ----------
class LoginRequest(BaseModel):
    email: Optional[EmailStr] = None
    username: Optional[str] = None  # Accepte aussi username (alias pour email)
    password: str


class LoginResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    expires_in: int = 3600
    refresh_token: Optional[str] = None
    user: dict  # Informations utilisateur basiques


# ---------- Registration Étudiant ----------
class StudentRegister(BaseModel):
    email: EmailStr
    password: str = Field(min_length=6)
    first_name: str
    last_name: str


# ---------- Registration Tuteur ----------
class TutorRegister(BaseModel):
    email: EmailStr
    password: str = Field(min_length=6)
    first_name: str
    last_name: str
    subjects: List[int]  # OBLIGATOIRE pour tuteur - IDs des matières


# ---------- Google OAuth ----------
class GoogleAuthIn(BaseModel):
    id_token: str  # Token ID Google
    is_tutor: bool = False
    subjects: Optional[List[int]] = None  # Requis si is_tutor=True


class GoogleAuthResponse(BaseModel):
    access_token: str
    token_type: str = "bearer"
    is_new_user: bool
    user: dict


# ---------- Password ----------
class PasswordChangeIn(BaseModel):
    current_password: str
    new_password: str = Field(min_length=6)


class PasswordResetRequestIn(BaseModel):
    email: EmailStr


class PasswordResetConfirmIn(BaseModel):
    token: str
    new_password: str = Field(min_length=6)


# ---------- User Info ----------
class UserOut(BaseModel):
    id: int
    email: str
    is_active: bool = True
    is_tutor: bool = False
    first_name: Optional[str] = None
    last_name: Optional[str] = None
    google_id: Optional[str] = None
