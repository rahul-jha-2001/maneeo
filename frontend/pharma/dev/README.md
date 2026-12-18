# Maneeo Pharmacy local dev stack

Run each step from the repository root unless noted. Uses only the local
Postgres on `localhost:5434` (`pharma_db_dev`) and the local Firebase Auth
emulator (`demo-maneeo-pharma`).

## 1. Start the Firebase Auth emulator

```bash
cd frontend/pharma/dev
npx -y firebase-tools@14 emulators:start --only auth --project demo-maneeo-pharma
```

## 2. Create and migrate `pharma_db_dev`

```bash
PGPASSWORD=postgres psql -h localhost -p 5434 -U postgres -tc \
  "SELECT 1 FROM pg_database WHERE datname = 'pharma_db_dev'" | grep -q 1 \
  || PGPASSWORD=postgres createdb -h localhost -p 5434 -U postgres pharma_db_dev

cd pharma/backend
DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/pharma_db_dev \
  uv run alembic upgrade head
```

## 3. Start the pharma API

```bash
cd pharma/backend
FIREBASE_AUTH_EMULATOR_HOST=127.0.0.1:9099 \
FIREBASE_PROJECT_ID=demo-maneeo-pharma \
DATABASE_URL=postgresql+psycopg://postgres:postgres@localhost:5434/pharma_db_dev \
  uv run uvicorn src.main:app --host 127.0.0.1 --port 8091
```

## 4. Build (dev mode) and serve the pharma frontend

```bash
PHARMA_DEV=1 python3 -I frontend/scripts/build.py --only pharma
python3 -I frontend/scripts/serve_pharma.py --port 8095 --api http://127.0.0.1:8091
```

## 5. Seed the example pharmacy

```bash
python3 -I frontend/scripts/pharma_dev_seed.py \
  --api http://127.0.0.1:8091 \
  --emulator http://127.0.0.1:9099
```

The seed script is idempotent, signs in `+919999900001` through the local Auth
emulator, creates (or reuses) "Sharma Medical Store" in Lucknow, adds a Form 20
licence, a consented pharmacist with a PNG photo, 60 imported medicines plus
one unknown-stock medicine, publishes the page, and prints the public URL.
