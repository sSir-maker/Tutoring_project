from alembic import op
import sqlalchemy as sa


# <<< GARDE ce que Alembic a généré chez toi >>>
revision = '20ebd054cd68'         # ← ne pas modifier
down_revision = '2e0108262ef7'    # ← ne pas modifier
branch_labels = None
depends_on = None


def upgrade():
    bind = op.get_bind()
    insp = sa.inspect(bind)

    # Etat actuel du schéma
    existing_cols = {c['name'] for c in insp.get_columns('help_requests')}
    existing_idx  = {i['name'] for i in insp.get_indexes('help_requests')}

    # Toujours travailler en batch sur SQLite
    with op.batch_alter_table('help_requests', schema=None) as batch:
        if 'status' not in existing_cols:
            batch.add_column(sa.Column('status', sa.String(), nullable=True, server_default='searching'))
        if 'accepted_tutor_id' not in existing_cols:
            batch.add_column(sa.Column('accepted_tutor_id', sa.Integer(), nullable=True))

        if 'ix_help_requests_status' not in existing_idx:
            batch.create_index('ix_help_requests_status', ['status'], unique=False)

        # La FK (facultative) uniquement si ce n'est PAS SQLite
        if bind.dialect.name != 'sqlite':
            # nom explicite pour pouvoir la supprimer proprement en downgrade
            batch.create_foreign_key(
                'fk_help_requests_accepted_tutor_id_users',
                'users', ['accepted_tutor_id'], ['id'],
            )

    # Normaliser les anciennes lignes (si NULL)
    op.execute("UPDATE help_requests SET status = 'searching' WHERE status IS NULL")


def downgrade():
    bind = op.get_bind()

    with op.batch_alter_table('help_requests', schema=None) as batch:
        # Supprimer la FK si on ne tourne pas sur SQLite
        if bind.dialect.name != 'sqlite':
            try:
                batch.drop_constraint('fk_help_requests_accepted_tutor_id_users', type_='foreignkey')
            except Exception:
                pass

        # Supprimer l’index s’il existe
        try:
            batch.drop_index('ix_help_requests_status')
        except Exception:
            pass

        # Supprimer les colonnes si elles existent
        # (sur SQLite récent c’est OK; sinon le batch recrée la table proprement)
        try:
            batch.drop_column('accepted_tutor_id')
        except Exception:
            pass
        try:
            batch.drop_column('status')
        except Exception:
            pass
