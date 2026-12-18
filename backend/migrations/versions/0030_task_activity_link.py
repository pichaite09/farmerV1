"""Link auto-created activities back to completed tasks."""
from alembic import op
import sqlalchemy as sa

revision = '0030_task_activity_link'
down_revision = '0029_drone_no_cycle'
branch_labels = None
depends_on = None


def upgrade():
    op.add_column('activities', sa.Column('task_id', sa.Uuid(), nullable=True))
    op.create_foreign_key(
        'activities_task_id_fkey', 'activities', 'tasks', ['task_id'], ['id'], ondelete='SET NULL',
    )
    op.create_index('uq_activities_task_id', 'activities', ['task_id'], unique=True)


def downgrade():
    op.drop_index('uq_activities_task_id', table_name='activities')
    op.drop_constraint('activities_task_id_fkey', 'activities', type_='foreignkey')
    op.drop_column('activities', 'task_id')
