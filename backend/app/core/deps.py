from uuid import UUID

from fastapi import Depends
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.database import get_session
from app.core.exceptions import NotAuthenticated, PermissionDenied
from app.core.redis import get_redis
from app.core.security import decode_access_token
from app.modules.auth.models import User

_bearer = HTTPBearer(auto_error=False)

# Re-exported so routers import every dependency from one place.
get_db = get_session
__all__ = ["get_db", "get_redis", "get_current_user", "require_role"]


async def get_current_user(
    creds: HTTPAuthorizationCredentials | None = Depends(_bearer),
    db: AsyncSession = Depends(get_db),
) -> User:
    if creds is None:
        raise NotAuthenticated("Authentication credentials were not provided.")
    payload = decode_access_token(creds.credentials)
    # Loaded every request so a deactivated account loses access immediately, not at token expiry.
    try:
        user_id = UUID(payload["sub"])
    except ValueError as e:
        raise NotAuthenticated("Invalid access token.") from e
    user = await db.get(User, user_id)
    if user is None:
        raise NotAuthenticated("User not found.")
    if not user.is_active:
        raise PermissionDenied("This account has been deactivated.")
    return user


def require_role(*roles: str):
    async def _dep(user: User = Depends(get_current_user)) -> User:
        if user.role not in roles:
            raise PermissionDenied("You do not have permission to perform this action.")
        return user

    return _dep
