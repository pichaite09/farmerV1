"""Drone jobs: task metadata and linked income transaction."""
from alembic import op
import sqlalchemy as sa

revision = '0028_drone_tasks'
down_revision = '0027_vehicle_fuel_type'
branch_labels = None
depends_on = None


def upgrade():
    op.add_column(
        'tasks',
        sa.Column('kind', sa.String(length=30), nullable=False, server_default=sa.text("'general'")),
    )
    op.add_column('tasks', sa.Column('area_rai', sa.Numeric(12, 2), nullable=True))
    op.add_column('tasks', sa.Column('amount', sa.Numeric(14, 2), nullable=True))
    op.add_column('tasks', sa.Column('income_transaction_id', sa.Uuid(), nullable=True))
    op.create_foreign_key(
        'tasks_income_transaction_id_fkey',
        'tasks',
        'transactions',
        ['income_transaction_id'],
        ['id'],
        ondelete='SET NULL',
    )


def downgrade():
    op.drop_constraint('tasks_income_transaction_id_fkey', 'tasks', type_='foreignkey')
    op.drop_column('tasks', 'income_transaction_id')
    op.drop_column('tasks', 'amount')
    op.drop_column('tasks', 'area_rai')
    op.drop_column('tasks', 'kind')
