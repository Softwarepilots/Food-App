# Summary: restaurant documents (FSSAI, PAN, GSTIN)

Date: 15 Dec 2026. Repository: `E:\food-app\Food-App`. Nothing has been committed to git yet.

## 0. Earlier work in this project (before the documents work)

1. **Scaling plan for 10,000 users**: written as a doc: https://claude.ai/artifact/BuRZr49PrQKSNmWe8GzMgX
   - P0 (fix first):
     - Per-IP rate limits on OTP break behind mobile carrier NAT (CGNAT).
     - The SMS OTP provider is still a stub, so production login isn't possible yet.
     - The DB pool (160 connections) is close to the Supabase pooler limit.
   - P1: Redis caching, a shared WebSocket pub/sub so the apps stop polling, Supabase Storage signed uploads, FCM push notifications, and managed Redis plus Sentry.
   - This was guidance only. No code was changed.
2. **Guide for file uploads** (Flutter, then FastAPI, then Supabase Storage):
   - Use a private bucket.
   - Keep the service-role/secret key on the server only.
   - Store the file path in the database, not a URL.
   - Hand out short-lived signed URLs when a file needs to be read.
3. **Step 2 of that guide**:
   - The Supabase keys went into `backend/.env`, which git ignores.
   - Only the variable names went into `backend/.env.example`.
   - The secret key was pasted into a chat, so rotate it before production. This file doesn't contain any key values.

## 1. What you asked for

1. Read `DATABASE_SCHEMA_UPDATED.sql` and write a SQL query for a restaurant documents table (FSSAI, PAN card, GSTIN certificate) in a new file.
2. Add document uploads for FSSAI, PAN and GSTIN to the existing restaurant setup page in `restaurant_app`, with an API call that uploads the files to Supabase.

## 2. Step 1: the documents table

**File:** `documents_query.sql` (repo root, plain SQL)

It follows the conventions in `DATABASE_SCHEMA_UPDATED.sql`: uuid ids, `timestamptz` timestamps, the `set_updated_at()` trigger, the existing `approval_status` enum, and the same PAN, FSSAI and GSTIN regex checks as the `restaurants` table.

- New enum `restaurant_document_type`: `fssai_license`, `pan_card`, `gstin_certificate`.
- New table `restaurant_documents` with these columns:
  - `restaurant_id`, which references `restaurants` and is deleted along with it.
  - `document_type` and `document_number`. The number format is checked for each type.
  - `storage_bucket` (default `documents`) and `storage_path`. The table stores the file's path, never a URL. The path can't start with `http` or `/`.
  - `original_filename`, `content_type` (PDF, JPEG, PNG or WEBP) and `file_size_bytes` (up to 10 MB).
  - `expiry_date`. FSSAI must have one; PAN and GSTIN must not.
  - `uploaded_by`.
  - Review fields: `verification_status` (pending, approved or rejected), `rejection_reason`, `reviewed_by` and `reviewed_at`. A rejection must include a reason.
  - `created_at` and `updated_at`.
- Each restaurant can have one document of each type (UNIQUE on `restaurant_id` + `document_type`).
- Indexes: one for the admin review queue (`verification_status`, `created_at`) and a partial index on `expiry_date` for FSSAI renewals.
- A trigger sends a document back to `pending` whenever its file, number or expiry date changes.
- I tested this on Postgres 16. Valid rows saved, and bad rows were refused (wrong PAN format, a URL as the path, a rejection with no reason, a duplicate type).

## 3. Step 2: upload feature (backend + Flutter)

### Packages you approved
- Backend: `python-multipart` (FastAPI needs it to accept file uploads) and `httpx` (moved from dev to runtime; used to call Supabase Storage).
- restaurant_app: `file_picker: ^13.6.0`.

### Backend (FastAPI)

| File | What changed |
|---|---|
| `backend/migrations/sql/0002_restaurant_documents.sql` | The table from step 1 as an Alembic migration. RLS is enabled with no policies. |
| `backend/migrations/versions/0002_restaurant_documents.py` | Alembic revision `0002_restaurant_documents` (comes after `0001_baseline`). It includes a downgrade. |
| `backend/app/core/config.py` | New settings: `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, `SUPABASE_DOCUMENTS_BUCKET` (default `documents`), `DOCUMENT_MAX_BYTES` (5 MB), `SIGNED_URL_SECONDS` (300) and the storage timeout. |
| `backend/.env.example` | The new variables. |
| `backend/pyproject.toml` | Added `httpx` and `python-multipart` to the runtime dependencies. |
| `backend/app/modules/restaurants/storage.py` (new) | Supabase Storage REST client: upload (never overwrites), delete and short-lived signed URL. |
| `backend/app/modules/restaurants/models.py` | `RestaurantDocument` mapping. |
| `backend/app/modules/restaurants/schemas.py` | `DocumentType`, per-type number validators and `RestaurantDocumentOut`. |
| `backend/app/modules/restaurants/repository.py` | `document_by_type()` (can lock the row) and `documents()`. |
| `backend/app/modules/restaurants/service.py` | `upload_document()` and `list_documents()`. |
| `backend/app/modules/restaurants/router.py` | Endpoints #53 and #54. |
| `backend/tests/test_restaurant_documents.py` (new) | Unit and integration tests, using a fake Supabase Storage. |

**Endpoints**
- `GET /api/v1/restaurants/{id}/documents/` (#53) returns the owner's documents, each with a `file_url` signed link that expires after 5 minutes.
- `POST /api/v1/restaurants/{id}/documents/` (#54) takes multipart form data: `document_type`, `document_number`, `expiry_date` (FSSAI only) and `file`.

**What the upload does**
1. Checks that the restaurant belongs to the caller. Another owner's restaurant gets a 404.
2. Validates the number's format and checks that it matches the restaurant's own PAN, FSSAI or GST number.
3. Checks the FSSAI expiry date: it's required and must be in the future.
4. Limits each owner to 20 uploads per hour (per user, not per IP).
5. Checks the size (5 MB) and works out the real file type from its first bytes. Only PDF, JPG and PNG are accepted.
6. Uploads the file to `documents/restaurants/<id>/<type>/<uuid>.<ext>`.
7. Inserts or replaces the row. If the database write fails, it deletes the new file. When a file is replaced, the old one is deleted after the commit, and the DB trigger sets the status back to `pending`.
8. If Storage is down, the API returns a 503 `storage_unavailable` error.

### Flutter (restaurant_app)

| File | What changed |
|---|---|
| `restaurant_app/pubspec.yaml` | Added `file_picker`. |
| `lib/core/constants/app_constants.dart` | Max document size (5 MB), allowed file types, upload timeout (90 s). |
| `lib/core/network/api_endpoints.dart` | `restaurantDocuments(id)`. |
| `lib/features/restaurant/data/models/restaurant_document_model.dart` (new) | `DocumentType`, `PickedDocument`, `DocumentUpload` and `RestaurantDocumentModel`. |
| `lib/features/restaurant/data/datasources/restaurant_remote_datasource.dart` | `getDocuments()` (#53) and `uploadDocument()` (#54, multipart). |
| `lib/features/restaurant/presentation/providers/restaurant_provider.dart` | `createRestaurant(..., documents:)` creates the restaurant, then uploads each document. If an upload fails, the next tap retries only the missing files and doesn't create the restaurant again (no 409). |
| `lib/features/restaurant/presentation/widgets/document_picker_field.dart` (new) | Form field to choose a file. It shows the file name and size, and lets the owner change or remove it. |
| `lib/features/restaurant/presentation/screens/restaurant_setup_screen.dart` | Adds the PAN card file, FSSAI expiry date and file, and GSTIN certificate file. GSTIN is required only if a GST number is entered. |
| `test/restaurant_document_datasource_test.dart` (new) | Tests for the upload and list calls. |

### Shared change in all four apps
`lib/core/network/auth_interceptor.dart` in `restaurant_app`, `admin_app`, `mobile` and `delivery_app`: when a token refresh retries a request, it now sends a fresh copy of a file upload. Before, the retry crashed because an upload's data can only be sent once. CLAUDE.md requires shared `core/` changes in all four apps.

### Docs
- `docs/api-db/README.md`: added #53, #54 and the `RestaurantDocument` shape, and changed the endpoint count to 54.
- `CLAUDE.md`: noted the new endpoints and the `file_picker` package.

## 4. Testing done
- Backend: ruff check and format pass. 14 logic tests passed against Postgres 16 with a fake Supabase. They cover a normal upload, replacing a file, validation errors, another owner (404), Storage down (503) and database-failure cleanup.
- Flutter: the analyzer reported no new issues, and the upload and retry tests passed. These ran on a copy of the changed files, because Flutter can't run on your device from here.
- Please run the full suites on your PC: `uv run pytest` and `flutter analyze && flutter test`.

## 5. What you need to do on your PC
1. In `backend`: `uv lock && uv sync`. The lock file couldn't be updated here because the device has no internet.
2. In Supabase, go to Storage and create a **private** bucket named `documents` (Public OFF).
3. `uv run alembic upgrade head`
4. In `restaurant_app`: `flutter pub get`
5. Optional: delete `backend/.ruff_cache/ruff-bin`. It's a temporary lint tool, and git ignores it.
6. Rotate the Supabase secret key before going to production. It was pasted into a chat earlier.

## 6. Known gaps and next steps
- If the app closes after the restaurant is created but before all uploads finish, the documents will be missing. Next step: a Documents section in Settings that uses #53 and #54.
- There's no admin screen yet to approve or reject documents.
- `documents_query.sql` is now covered by migration 0002. Keep it for reference only, and don't run both.
