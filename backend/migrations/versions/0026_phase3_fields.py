"""Phase 3 data fields: fuel liters/price, cycle yield/target harvest/budget."""
from alembic import op
import sqlalchemy as sa

revision = '0026_phase3_fields'
down_revision = '0025_announcement_cutoff'
branch_labels = None
depends_on = None


def upgrade():
    op.add_column('fuel_records', sa.Column('liters', sa.Numeric(12, 2), nullable=True))
    op.add_column('fuel_records', sa.Column('price_per_liter', sa.Numeric(14, 2), nullable=True))
    op.add_column('production_cycles', sa.Column('yield_amount', sa.Numeric(14, 2), nullable=True))
    op.add_column('production_cycles', sa.Column('yield_unit', sa.String(length=30), nullable=True))
    op.add_column('production_cycles', sa.Column('target_harvest_date', sa.Date(), nullable=True))
    op.add_column('production_cycles', sa.Column('budget_amount', sa.Numeric(14, 2), nullable=True))
    op.drop_constraint('attachments_parent_type_valid', 'attachments', type_='check')
    op.create_check_constraint(
        'attachments_parent_type_valid',
        'attachments',
        "parent_type IN ('plot', 'activity', 'field_inspection', 'task', 'announcement', 'transaction')",
    )


def downgrade():
    op.drop_constraint('attachments_parent_type_valid', 'attachments', type_='check')
    op.create_check_constraint(
        'attachments_parent_type_valid',
        'attachments',
        "parent_type IN ('plot', 'activity', 'field_inspection', 'task', 'announcement')",
    )
    op.drop_column('production_cycles', 'budget_amount')
    op.drop_column('production_cycles', 'target_harvest_date')
    op.drop_column('production_cycles', 'yield_unit')
    op.drop_column('production_cycles', 'yield_amount')
    op.drop_column('fuel_records', 'price_per_liter')
    op.drop_column('fuel_records', 'liters')
