from fastapi import APIRouter

router = APIRouter(tags=["reviews"])

# TODO: endpoints from docs/api-db/README.md section 2. Follow modules/auth:
# router.py (HTTP only) -> service.py (rules) -> repository.py (SQL) + schemas.py + models.py
#  28 POST /orders/{id}/review/  (food_review_allowed trigger is the final guard)
