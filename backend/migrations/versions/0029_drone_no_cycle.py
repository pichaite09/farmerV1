"""Drone tasks are not tied to a production cycle."""
from alembic import op
import sqlalchemy as sa

revision = '0029_drone_no_cycle'
down_revision = '0028_drone_tasks'
branch_labels = None
depends_on = None


def upgrade():
    op.alter_column('tasks', 'cycle_id', existing_type=sa.Uuid(), nullable=True)


def downgrade():
    bind = op.get_bind()
    if bind.execute(sa.text('SELECT EXISTS (SELECT 1 FROM tasks WHERE cycle_id IS NULL)')).scalar():
        raise RuntimeError('cannot downgrade while tasks without cycle exist')
    op.alter_column('tasks', 'cycle_id', existing_type=sa.Uuid(), nullable=False)
