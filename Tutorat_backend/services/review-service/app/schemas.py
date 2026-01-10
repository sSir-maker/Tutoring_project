# schemas.py pour review-service
from pydantic import BaseModel, ConfigDict, Field
from typing import Optional, Dict
from datetime import datetime


# ---------- Review ----------
class ReviewCreate(BaseModel):
    booking_id: int
    tutor_id: int
    rating: int = Field(ge=1, le=5)  # 1 à 5 étoiles
    comment: Optional[str] = None


class ReviewOut(BaseModel):
    id: int
    booking_id: int
    student_id: int
    tutor_id: int
    rating: int
    comment: Optional[str] = None
    created_at: datetime
    model_config = ConfigDict(from_attributes=True)


# ---------- Tutor Rating Stats ----------
class TutorRatingOut(BaseModel):
    tutor_id: int
    average_rating: float
    total_reviews: int
    rating_distribution: Dict[int, int] = {}  # {1: count, 2: count, ...}
    updated_at: Optional[datetime] = None
    model_config = ConfigDict(from_attributes=True)


# ---------- Review List ----------
class ReviewListOut(BaseModel):
    reviews: list[ReviewOut]
    total: int
    average_rating: Optional[float] = None
