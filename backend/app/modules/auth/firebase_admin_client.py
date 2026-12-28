import firebase_admin
from firebase_admin import auth as firebase_auth
from firebase_admin import credentials

from app.core.config import settings
from app.core.exceptions import NotAuthenticated

_app: firebase_admin.App | None = None


def firebase_app() -> firebase_admin.App:
    """The one firebase-admin app (login token checks and FCM push share it)."""
    global _app
    if _app is None:
        if not settings.firebase_service_account_path:
            raise RuntimeError("FIREBASE_SERVICE_ACCOUNT_PATH is not configured; cannot use Firebase.")
        cred = credentials.Certificate(settings.firebase_service_account_path)
        _app = firebase_admin.initialize_app(cred, {"projectId": settings.firebase_project_id})
    return _app


def verify_firebase_id_token(id_token: str) -> dict:
    """Verifies a Firebase Phone Auth ID token and returns its decoded claims.
    Raises NotAuthenticated for any invalid, expired or revoked token."""
    try:
        return firebase_auth.verify_id_token(id_token, app=firebase_app(), check_revoked=True)
    except firebase_auth.RevokedIdTokenError as exc:
        raise NotAuthenticated("This sign-in session was revoked. Please sign in again.") from exc
    except (
        firebase_auth.InvalidIdTokenError,
        firebase_auth.ExpiredIdTokenError,
        firebase_auth.CertificateFetchError,
        ValueError,
    ) as exc:
        raise NotAuthenticated("Invalid or expired sign-in token.") from exc
