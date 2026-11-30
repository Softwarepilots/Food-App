from fastapi import APIRouter

router = APIRouter(tags=["notifications"])

# TODO: endpoints from docs/api-db/README.md section 2. Follow modules/auth:
# router.py (HTTP only) -> service.py (rules) -> repository.py (SQL) + schemas.py + models.py
#  POST /notifications/devices/  register FCM token (user_device_tokens)
#  GET  /notifications/            list (notifications table)
