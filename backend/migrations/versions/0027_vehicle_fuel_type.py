"""Vehicle default fuel type for automatic fuel-fill records."""
from alembic import op
import sqlalchemy as sa

revision = '0027_vehicle_fuel_type'
down_revision = '0026_phase3_fields'
branch_labels = None
depends_on = None


def upgrade():
    op.add_column(
        'vehicles',
        sa.Column('fuel_type', sa.String(length=100), nullable=False, server_default=sa.text("'ดีเซล'")),
    )


def downgrade():
    op.drop_column('vehicles', 'fuel_type')
