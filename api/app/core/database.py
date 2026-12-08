"""The database (shared lfd-api ``Database``): engine and pool, the session dependency, readiness."""
from lfd_api.database import Database

from app.core.config import settings

database = Database(settings.database_url, pool_recycle=3600)
engine = database.engine
db_url = database.url
get_session = database.get_session
init_db = database.init_db  # tests; production uses Alembic
check_connection = database.check_connection
