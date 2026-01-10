import asyncio
import json
import os

import socketio

DEFAULT_BASE_URL = os.environ.get("SOCKETIO_URL", "http://localhost:5006")
DEFAULT_ROOM = os.environ.get("SOCKETIO_ROOM", "help_request:1")
DEFAULT_HELP_REQUEST_ID = int(os.environ.get("SOCKETIO_HELP_REQUEST_ID", "1"))
DEFAULT_SENDER_ID = int(os.environ.get("SOCKETIO_SENDER_ID", "42"))

sio = socketio.AsyncClient()


@sio.event
async def connect():
    print(f"✅ Connecté à {DEFAULT_BASE_URL}")
    await sio.emit(
        "join_room",
        {
            "room": DEFAULT_ROOM,
            "help_request_id": DEFAULT_HELP_REQUEST_ID,
            "sender_id": DEFAULT_SENDER_ID,
        },
    )
    print(f"➡️ Rejoint la room {DEFAULT_ROOM}")


@sio.event
async def disconnect():
    print("🔌 Déconnecté")


@sio.on("chat_message")
async def handle_chat_message(data):
    print("📨 chat_message reçu :", json.dumps(data, ensure_ascii=False))


@sio.on("chat_message_updated")
async def handle_chat_message_updated(data):
    print("♻️ chat_message_updated reçu :", json.dumps(data, ensure_ascii=False))


@sio.on("chat_message_deleted")
async def handle_chat_message_deleted(data):
    print("🗑️ chat_message_deleted reçu :", json.dumps(data, ensure_ascii=False))


@sio.on("system")
async def handle_system(data):
    print("ℹ️  system :", json.dumps(data, ensure_ascii=False))


@sio.on("error")
async def handle_error(data):
    print("⚠️  erreur reçue :", json.dumps(data, ensure_ascii=False))


async def main():
    await sio.connect(DEFAULT_BASE_URL, transports=["websocket"])

    await sio.emit(
        "chat_message",
        {
            "room": DEFAULT_ROOM,
            "help_request_id": DEFAULT_HELP_REQUEST_ID,
            "sender_id": DEFAULT_SENDER_ID,
            "msg_type": "text",
            "content": {"text": "Message de test depuis le script Socket.IO"},
        },
    )
    print("✅ Message de test envoyé")

    print("⌛ En attente d'événements (Ctrl+C pour quitter)...")
    try:
        await sio.wait()
    except KeyboardInterrupt:
        pass

    await sio.disconnect()


if __name__ == "__main__":
    asyncio.run(main())
