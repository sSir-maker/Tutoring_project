# alembic/versions/2e0108262ef7_subjects_defaults_non_null.py

from alembic import op
import sqlalchemy as sa

# revision identifiers, used by Alembic.
revision = "2e0108262ef7"
down_revision = "2a363ab20c1f"  # <- leave as is in your file
branch_labels = None
depends_on = None

def upgrade():
    bind = op.get_bind()
    insp = sa.inspect(bind)
    cols = {c["name"] for c in insp.get_columns("subjects")}

    # 1) Add the columns if they don't exist yet (nullable for now)
    if "difficulty" not in cols:
        op.add_column("subjects", sa.Column("difficulty", sa.Integer(), nullable=True))
    if "demand_window_minutes" not in cols:
        op.add_column("subjects", sa.Column("demand_window_minutes", sa.Integer(), nullable=True))

    # 2) Fill existing rows with defaults
    op.execute("UPDATE subjects SET difficulty = COALESCE(difficulty, 1)")
    op.execute("UPDATE subjects SET demand_window_minutes = COALESCE(demand_window_minutes, 60)")

    # 3) Enforce NOT NULL using batch mode (SQLite-safe: table is recreated)
    with op.batch_alter_table("subjects", recreate="always") as batch_op:
        batch_op.alter_column(
            "difficulty",
            existing_type=sa.Integer(),
            nullable=False,
            server_default="1",
        )
        batch_op.alter_column(
            "demand_window_minutes",
            existing_type=sa.Integer(),
            nullable=False,
            server_default="60",
        )


def downgrade():
    # Keep it simple for SQLite: drop columns if present
    bind = op.get_bind()
    insp = sa.inspect(bind)
    cols = {c["name"] for c in insp.get_columns("subjects")}
    if "difficulty" in cols or "demand_window_minutes" in cols:
        with op.batch_alter_table("subjects", recreate="always") as batch_op:
            if "difficulty" in cols:
                batch_op.drop_column("difficulty")
            if "demand_window_minutes" in cols:
                batch_op.drop_column("demand_window_minutes")
