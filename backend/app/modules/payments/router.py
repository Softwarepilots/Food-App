from fastapi import APIRouter

router = APIRouter(tags=["payments"])

# TODO: endpoints from docs/api-db/README.md section 2. Follow modules/auth:
# router.py (HTTP only) -> service.py (rules) -> repository.py (SQL) + schemas.py + models.py
#  POST /payments/{order_id}/create/   POST /payments/webhook/
#  Webhook: verify the gateway signature on the raw body BEFORE parsing; dedupe on
#  payment_webhook_events; never trust amount/status sent by the app.
