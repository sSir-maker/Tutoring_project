# schemas.py pour notification-service
from pydantic import BaseModel, ConfigDict
from typing import Optional, List, Any
from datetime import datetime


# ---------- Notification ----------
class NotificationCreate(BaseModel):
    user_id: int
    title: str
    message: str
    type: Optional[str] = None  # "help_request", "booking", "payment", "system"
    data: Optional[dict] = None  # Données additionnelles


class NotificationOut(BaseModel):
    id: int
    user_id: int
    title: str
    message: str
    type: Optional[str] = None
    data: Optional[Any] = None
    read: bool = False
    read_at: Optional[datetime] = None
    created_at: datetime
    model_config = ConfigDict(from_attributes=True)


class NotificationListOut(BaseModel):
    notifications: List[NotificationOut]
    total: int
    unread_count: int


class MarkReadIn(BaseModel):
    notification_ids: List[int]


# ---------- Device Token ----------
class DeviceTokenIn(BaseModel):
    token: str
    platform: Optional[str] = None  # "ios" | "android" | "web"
    device_name: Optional[str] = None
    app_version: Optional[str] = None


class DeviceTokenOut(BaseModel):
    id: int
    user_id: int
    token: str
    platform: Optional[str] = None
    device_name: Optional[str] = None
    is_active: bool = True
    created_at: Optional[datetime] = None
    model_config = ConfigDict(from_attributes=True)


# ---------- Push Notification ----------
class PushNotificationIn(BaseModel):
    """Envoi d'une notification push"""
    user_ids: List[int]
    title: str
    body: str
    data: Optional[dict] = None  # Données additionnelles pour l'app


class PushNotificationToTutorsIn(BaseModel):
    """Envoi d'une notification push à des tuteurs spécifiques"""
    tutor_ids: List[int]
    title: str
    body: str
    type: str = "new_help_request"
    help_request_id: Optional[int] = None
    data: Optional[dict] = None
