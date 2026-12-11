#!/bin/sh
set -eu

echo "Waiting for PostgreSQL..."

python - <<'PY'
import os
import time
import psycopg2

for attempt in range(30):
    try:
        conn = psycopg2.connect(
            host=os.environ.get("DB_HOST", "db"),
            port=int(os.environ.get("DB_PORT", "5432")),
            dbname=os.environ.get("DB_NAME", "orders"),
            user=os.environ.get("DB_USER", "orders"),
            password=os.environ["DB_PASSWORD"],
            connect_timeout=3,
        )

        with conn, conn.cursor() as cur:
            cur.execute("""
                CREATE TABLE IF NOT EXISTS orders (
                    id SERIAL PRIMARY KEY,
                    item TEXT NOT NULL,
                    quantity INTEGER NOT NULL CHECK (quantity > 0),
                    created_at TIMESTAMPTZ DEFAULT now()
                )
            """)

        conn.close()
        print("Database is ready.")
        break

    except psycopg2.OperationalError:
        if attempt == 29:
            raise
        time.sleep(2)
PY

exec "$@"
