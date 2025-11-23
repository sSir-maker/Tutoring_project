# realtime.py
from typing import Dict, Set, Any, Optional
import json
from fastapi import APIRouter, WebSocket, WebSocketDisconnect, Query
from jose import jwt, JWTError
from starlette.websockets import WebSocketState
from sqlalchemy.orm import Session

from database import SessionLocal
from models import User
from settings import JWT_SECRET, JWT_ALG  # adapte si besoin

router = APIRouter(prefix="/ws", tags=["realtime"])

class ConnectionManager:
    def __init__(self):
        # room_id (help_request_id) -> set(WebSocket)
        self.rooms: Dict[str, Set[WebSocket]] = {}

    async def connect(self, room: str, websocket: WebSocket):
        await websocket.accept()
        self.rooms.setdefault(room, set()).add(websocket)

    def disconnect(self, room: str, websocket: WebSocket):
        if room in self.rooms and websocket in self.rooms[room]:
            self.rooms[room].remove(websocket)
            if not self.rooms[room]:
                del self.rooms[room]

    async def broadcast(self, room: str, message: dict, skip: Optional[WebSocket] = None):
        if room not in self.rooms:
            return
        data = json.dumps(message)
        dead = []
        for ws in list(self.rooms[room]):
            if skip is not None and ws is skip:
                continue
            try:
                if ws.application_state == WebSocketState.CONNECTED:
                    await ws.send_text(data)
                else:
                    dead.append(ws)
            except Exception:
                dead.append(ws)
        for ws in dead:
            self.disconnect(room, ws)

manager = ConnectionManager()

def get_user_from_token(token: str) -> Optional[User]:
    try:
        payload = jwt.decode(token, JWT_SECRET, algorithms=[JWT_ALG])
        user_id = payload.get("sub")
        if not user_id:
            return None
        db: Session = SessionLocal()
        try:
            return db.query(User).filter(User.id == int(user_id)).first()
        finally:
            db.close()
    except JWTError:
        return None

@router.websocket("/instant-help/{help_request_id}")
async def ws_instant_help(websocket: WebSocket, help_request_id: str, token: str = Query(None)):
    # Auth simple via ?token=JWT
    if not token:
        await websocket.close(code=4401)
        return

    user = get_user_from_token(token)
    if user is None:
        await websocket.close(code=4401)
        return

    room = str(help_request_id)
    print(f"[WS] CONNECT user={user.id} is_tutor={user.is_tutor} room={room}")
    await manager.connect(room, websocket)

    # Annonce la présence
    await manager.broadcast(room, {
        "type": "user_joined",
        "user": {"id": user.id, "email": user.email, "is_tutor": user.is_tutor}
    }, skip=None)

    try:
        while True:
            raw = await websocket.receive_text()
            try:
                msg = json.loads(raw)
            except Exception:
                continue

            mtype = msg.get("type")

            # chat
            if mtype == "chat_message" or mtype == "chat_text":
                text = (msg.get("text") or "").strip()
                if not text:
                    continue
                await manager.broadcast(room, {
                    "type": "chat_text",
                    "from": {"id": user.id, "is_tutor": user.is_tutor},
                    "text": text,
                }, skip=websocket)

            elif mtype == "chat_image":
                url = msg.get("url")
                if not url:
                    continue
                await manager.broadcast(room, {
                    "type": "chat_image",
                    "from": {"id": user.id, "is_tutor": user.is_tutor},
                    "url": url,
                }, skip=websocket)

            # présence / statut
            elif mtype == "join":
                await manager.broadcast(room, {
                    "type": "user_joined",
                    "user": {"id": user.id, "email": user.email, "is_tutor": user.is_tutor}
                }, skip=websocket)

            elif mtype == "tutor_joined":
                print(f"[WS] tutor_joined by user={user.id} room={room}")
                await manager.broadcast(room, {
                    "type": "tutor_joined",
                    "tutor_id": user.id
                }, skip=None)

            elif mtype == "session_start" or mtype == "start":
                await manager.broadcast(room, {"type": "start", "by": user.id}, skip=None)

            elif mtype == "session_end" or mtype == "end":
                await manager.broadcast(room, {"type": "end", "by": user.id}, skip=None)

            # WebRTC signalling
            elif mtype == "webrtc_offer":
                await manager.broadcast(room, {
                    "type": "webrtc_offer",
                    "from": {"id": user.id},
                    "sdp": msg.get("sdp")
                }, skip=websocket)

            elif mtype == "webrtc_answer":
                await manager.broadcast(room, {
                    "type": "webrtc_answer",
                    "from": {"id": user.id},
                    "sdp": msg.get("sdp")
                }, skip=websocket)

            elif mtype == "webrtc_ice":
                await manager.broadcast(room, {
                    "type": "webrtc_ice",
                    "from": {"id": user.id},
                    "candidate": msg.get("candidate")
                }, skip=websocket)

            # NOUVEAU : le tuteur envoie le client_secret au student
            elif mtype == "billing_ready":
                await manager.broadcast(room, {
                    "type": "billing_ready",
                    "booking_id": msg.get("booking_id"),
                    "client_secret": msg.get("client_secret"),
                }, skip=websocket)

            # sinon on ignore
    except WebSocketDisconnect:
        print(f"[WS] DISCONNECT user={user.id} room={room}")
        manager.disconnect(room, websocket)
        await manager.broadcast(room, {"type": "user_left", "user_id": user.id}, skip=None)
