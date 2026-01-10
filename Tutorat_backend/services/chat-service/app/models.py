from . import db
from sqlalchemy import BigInteger, Text, DateTime, CheckConstraint
from sqlalchemy.dialects.postgresql import JSONB
from datetime import datetime


class Message(db.Model):
    __tablename__ = 'messages'

    id = db.Column(BigInteger, primary_key=True, autoincrement=True)
    help_request_id = db.Column(BigInteger, nullable=False)
    booking_id = db.Column(BigInteger)
    sender_id = db.Column(BigInteger, nullable=False)
    msg_type = db.Column(Text, nullable=False, default='text')
    content = db.Column(JSONB, nullable=False)
    created_at = db.Column(DateTime(timezone=True), nullable=False, server_default=db.func.now())

    __table_args__ = (
        CheckConstraint(
            "msg_type IN ('text','image','webrtc_offer','webrtc_answer','webrtc_ice','typing','system')",
            name='check_message_type'
        ),
    )

    def to_dict(self):
        return {
            'id': self.id,
            'help_request_id': self.help_request_id,
            'booking_id': self.booking_id,
            'sender_id': self.sender_id,
            'msg_type': self.msg_type,
            'content': self.content,
            'created_at': self.created_at.isoformat() if self.created_at else None,
        }

