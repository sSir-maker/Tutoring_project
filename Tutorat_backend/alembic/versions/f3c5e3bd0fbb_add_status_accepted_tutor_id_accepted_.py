from alembic import op
import sqlalchemy as sa

# Révisions
revision = 'f3c5e3bd0fbb'
down_revision = '86731aaaabfe'
branch_labels = None
depends_on = None


def _has_column(inspector, table, column):
    return column in {c['name'] for c in inspector.get_columns(table)}


def _has_fk(inspector, table, fk_name=None, referred_table=None, local_cols=None):
    for fk in inspector.get_foreign_keys(table):
        # test par nom explicite
        if fk_name and fk.get('name') == fk_name:
            return True
        # test par destination + colonnes locales
        if referred_table and fk.get('referred_table') == referred_table:
            if not local_cols or fk.get('constrained_columns') == local_cols:
                return True
    return False


def upgrade():
    bind = op.get_bind()
    insp = sa.inspect(bind)

    # 1) Colonnes simples: status, accepted_at (on les ajoute seulement si absentes)
    if not _has_column(insp, 'help_requests', 'status'):
        with op.batch_alter_table('help_requests') as batch:
            batch.add_column(sa.Column('status', sa.String(length=50), nullable=False, server_default='searching'))
        # retire le server_default uniquement si on vient de créer la colonne
        with op.batch_alter_table('help_requests') as batch:
            batch.alter_column('status', server_default=None)

    if not _has_column(insp, 'help_requests', 'accepted_at'):
        with op.batch_alter_table('help_requests') as batch:
            batch.add_column(sa.Column('accepted_at', sa.DateTime(), nullable=True))

    # 2) Colonne + FK: accepted_tutor_id (selon présence)
    fk_name = 'fk_help_requests_accepted_tutor_id_users_id'
    col_exists = _has_column(insp, 'help_requests', 'accepted_tutor_id')
    fk_exists = _has_fk(insp, 'help_requests', fk_name=fk_name) or \
                _has_fk(insp, 'help_requests', referred_table='users', local_cols=['accepted_tutor_id'])

    if not col_exists:
        # Ajoute la colonne + FK dans un batch recréé (SQLite)
        with op.batch_alter_table('help_requests', recreate='always') as batch:
            batch.add_column(sa.Column('accepted_tutor_id', sa.Integer(), nullable=True))
            batch.create_foreign_key(
                fk_name,
                'users',
                ['accepted_tutor_id'],
                ['id'],
            )
    elif not fk_exists:
        # Colonne déjà là, il manque juste la FK → recréer la table pour l’ajouter proprement
        with op.batch_alter_table('help_requests', recreate='always') as batch:
            batch.create_foreign_key(
                fk_name,
                'users',
                ['accepted_tutor_id'],
                ['id'],
            )


def downgrade():
    bind = op.get_bind()
    insp = sa.inspect(bind)

    fk_name = 'fk_help_requests_accepted_tutor_id_users_id'
    fk_exists = _has_fk(insp, 'help_requests', fk_name=fk_name)

    # Supprimer la FK si présente (recreate pour SQLite)
    if fk_exists:
        with op.batch_alter_table('help_requests', recreate='always') as batch:
            batch.drop_constraint(fk_name, type_='foreignkey')

    # Supprimer la colonne accepted_tutor_id si présente
    if _has_column(insp, 'help_requests', 'accepted_tutor_id'):
        with op.batch_alter_table('help_requests', recreate='always') as batch:
            batch.drop_column('accepted_tutor_id')

    # Supprimer accepted_at / status si présents
    drop_any = []
    if _has_column(insp, 'help_requests', 'accepted_at'):
        drop_any.append('accepted_at')
    if _has_column(insp, 'help_requests', 'status'):
        drop_any.append('status')

    if drop_any:
        with op.batch_alter_table('help_requests') as batch:
            for c in drop_any:
                batch.drop_column(c)
