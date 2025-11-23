"""add accepted_at to help_requests

Revision ID: ad4677cd017d
Revises: 20ebd054cd68
Create Date: 2025-11-12 04:04:17.385497

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = 'ad4677cd017d'
down_revision: Union[str, Sequence[str], None] = '20ebd054cd68'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade():
    # Batch mode = indispensable sur SQLite
    with op.batch_alter_table('help_requests') as batch_op:
        batch_op.add_column(sa.Column('accepted_at', sa.DateTime(), nullable=True))

    # (Optionnel) backfill si tu veux pré-remplir pour les demandes déjà "accepted"
    # op.execute("UPDATE help_requests SET accepted_at = CURRENT_TIMESTAMP WHERE status='accepted' AND accepted_at IS NULL")

def downgrade():
    with op.batch_alter_table('help_requests') as batch_op:
        batch_op.drop_column('accepted_at')
