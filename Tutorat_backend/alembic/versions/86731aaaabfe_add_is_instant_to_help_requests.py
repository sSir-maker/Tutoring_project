"""add is_instant to help_requests

Revision ID: 86731aaaabfe
Revises: ad4677cd017d
Create Date: 2025-11-16 21:36:49.585877

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = '86731aaaabfe'
down_revision: Union[str, Sequence[str], None] = 'ad4677cd017d'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade():
    with op.batch_alter_table('help_requests') as batch:
        # ajoute/maintient les colonnes dont tu as besoin
        batch.add_column(sa.Column('is_instant', sa.Boolean(), server_default=sa.text('0'), nullable=False))
        # si tu ajoutes aussi ces colonnes dans cette révision, garde-les ici :
        # batch.add_column(sa.Column('status', sa.String(), server_default='searching', nullable=False))
        # batch.add_column(sa.Column('accepted_tutor_id', sa.Integer(), nullable=True))
        # batch.add_column(sa.Column('accepted_at', sa.DateTime(), nullable=True))

        # ⚠️ IMPORTANT : donner un NOM au FK
        # ne l’appelle que si 'accepted_tutor_id' est ajouté/existe dans cette révision
        # Sinon, supprime carrément cette ligne.
        batch.create_foreign_key(
            'fk_help_requests_accepted_tutor_id_users',  # <- NOM EXPLICITE
            'users',
            ['accepted_tutor_id'],
            ['id'],
        )

    # Optionnel: retirer les server_default
    with op.batch_alter_table('help_requests') as batch:
        batch.alter_column('is_instant', server_default=None)
        # batch.alter_column('status', server_default=None)


def downgrade():
    with op.batch_alter_table('help_requests') as batch:
        # Supprime le FK s’il a été créé dans cette révision
        batch.drop_constraint('fk_help_requests_accepted_tutor_id_users', type_='foreignkey')
        # Supprime les colonnes ajoutées par *cette* révision
        # batch.drop_column('accepted_at')
        # batch.drop_column('accepted_tutor_id')
        # batch.drop_column('status')
        batch.drop_column('is_instant')
