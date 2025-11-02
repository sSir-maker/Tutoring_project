# realtime.py
from typing import Dict, Set, Any
import json
from fastapi import APIRouter, WebSocket, WebSocketDisconnect, Query
from jose import jwt, JWTError
from starlette.websockets import WebSocketState
from sqlalchemy.orm import Session

from database import SessionLocal
from models import User
from settings import JWT_SECRET, JWT_ALG  # adapte si besoin

router = APIRouter(prefix="/ws", tags=["realtime"])

# Room = help_request_id -> set of websockets
class ConnectionManager:
    def __init__(self):
        self.rooms: Dict[str, Set[WebSocket]] = {}

    async def connect(self, room: str, websocket: WebSocket):
        await websocket.accept()
        self.rooms.setdefault(room, set()).add(websocket)

    def disconnect(self, room: str, websocket: WebSocket):
        if room in self.rooms and websocket in self.rooms[room]:
            self.rooms[room].remove(websocket)
            if not self.rooms[room]:
                del self.rooms[room]

    async def broadcast(self, room: str, message: dict):
        if room not in self.rooms:
            return
        data = json.dumps(message)
        dead = []
        for ws in list(self.rooms[room]):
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


def _get_user_from_sub(db: Session, sub: str) -> User | None:
    # sub peut être un int (id) ou un email
    try:
        uid = int(sub)
        u = db.query(User).filter(User.id == uid).first()
        if u:
            return u
    except Exception:
        pass
    # sinon, email
    return db.query(User).filter(User.email == sub).first()


def get_user_from_token(token: str) -> User | None:
    try:
        payload = jwt.decode(token, JWT_SECRET, algorithms=[JWT_ALG])
        sub = payload.get("sub")
        if not sub:
            return None
        db: Session = SessionLocal()
        try:
            return _get_user_from_sub(db, str(sub))
        finally:
            db.close()
    except JWTError:
        return None


@router.websocket("/instant-help/{help_request_id}")
async def ws_instant_help(websocket: WebSocket, help_request_id: str, token: str = Query(None)):
    if not token:
        await websocket.close(code=4401)
        return

    user = get_user_from_token(token)
    if user is None:
        await websocket.close(code=4401)
        return

    room = str(help_request_id)
    await manager.connect(room, websocket)

    # signale qu'un user a rejoint (utile pour présence)
    await manager.broadcast(room, {
        "type": "user_joined",
        "user": {"id": user.id, "email": user.email, "is_tutor": bool(user.is_tutor)}
    })

    try:
        while True:
            raw = await websocket.receive_text()
            try:
                msg = json.loads(raw)
            except Exception:
                continue

            mtype = msg.get("type")

            # JOIN (déclare le rôle et auto-broadcast tutor_joined si tuteur)
            if mtype == "join":
                role = (msg.get("role") or "").lower()
                # annonce générique
                await manager.broadcast(room, {
                    "type": "user_joined",
                    "user": {"id": user.id, "email": user.email, "is_tutor": user.is_tutor}
                })
                # BONUS: si tuteur, broadcast dédié avec tutor_id
                if role == "tutor":
                    await manager.broadcast(room, {"type": "tutor_joined", "tutor_id": user.id})
                continue

            # CHAT
            elif mtype == "chat_text":
                text = (msg.get("text") or "").strip()
                if text:
                    await manager.broadcast(room, {
                        "type": "chat_text",
                        "from": {"id": user.id, "is_tutor": bool(user.is_tutor)},
                        "text": text,
                    })

            elif mtype == "chat_image":
                url = (msg.get("url") or "").strip()
                if url:
                    await manager.broadcast(room, {
                        "type": "chat_image",
                        "from": {"id": user.id, "is_tutor": bool(user.is_tutor)},
                        "url": url,
                    })

            elif mtype == "typing":
                await manager.broadcast(room, {
                    "type": "typing",
                    "from": {"id": user.id, "is_tutor": bool(user.is_tutor)},
                })

            # SESSION
            elif mtype == "start":
                await manager.broadcast(room, {"type": "start", "by": user.id})
            elif mtype == "end":
                await manager.broadcast(room, {"type": "end", "by": user.id})

            # WebRTC
            elif mtype == "webrtc_offer":
                sdp = msg.get("sdp")
                if sdp:
                    await manager.broadcast(room, {"type": "webrtc_offer", "sdp": sdp, "from": user.id})
            elif mtype == "webrtc_answer":
                sdp = msg.get("sdp")
                if sdp:
                    await manager.broadcast(room, {"type": "webrtc_answer", "sdp": sdp, "from": user.id})
            elif mtype == "webrtc_ice":
                cand = msg.get("candidate")
                if cand:
                    await manager.broadcast(room, {"type": "webrtc_ice", "candidate": cand, "from": user.id})

            # compat: si un client envoie explicitement tutor_joined
            elif mtype == "tutor_joined":
                await manager.broadcast(room, {"type": "tutor_joined", "tutor_id": user.id})

    except WebSocketDisconnect:
        manager.disconnect(room, websocket)
        await manager.broadcast(room, {"type": "user_left", "user_id": user.id})
