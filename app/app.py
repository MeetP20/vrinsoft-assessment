"""ShopLite orders-api: a small service used for the DevOps practical assessment."""
import os
import time

import psycopg2
from flask import Flask, Response, jsonify, request, g
from prometheus_client import CONTENT_TYPE_LATEST, Counter, Histogram, generate_latest

app = Flask(__name__)

REQUESTS = Counter(
    "http_requests_total", "Total HTTP requests", ["method", "endpoint", "status"]
)
LATENCY = Histogram(
    "http_request_duration_seconds", "HTTP request latency", ["method", "endpoint"]
)


def get_conn():
    return psycopg2.connect(
        host=os.environ.get("DB_HOST", "localhost"),
        port=int(os.environ.get("DB_PORT", "5432")),
        dbname=os.environ.get("DB_NAME", "orders"),
        user=os.environ.get("DB_USER", "orders"),
        password=os.environ.get("DB_PASSWORD", ""),
        connect_timeout=3,
    )


def init_db():
    with get_conn() as conn, conn.cursor() as cur:
        cur.execute(
            """CREATE TABLE IF NOT EXISTS orders (
                   id SERIAL PRIMARY KEY,
                   item TEXT NOT NULL,
                   quantity INTEGER NOT NULL CHECK (quantity > 0),
                   created_at TIMESTAMPTZ DEFAULT now()
               )"""
        )


@app.before_request
def start_timer():
    g.start = time.time()


@app.after_request
def record_metrics(response):
    endpoint = request.url_rule.rule if request.url_rule else "unknown"
    if endpoint != "/metrics":
        LATENCY.labels(request.method, endpoint).observe(time.time() - g.start)
        REQUESTS.labels(request.method, endpoint, response.status_code).inc()
    return response


@app.get("/health")
def health():
    return jsonify(status="ok")


@app.get("/ready")
def ready():
    try:
        with get_conn() as conn, conn.cursor() as cur:
            cur.execute("SELECT 1")
        return jsonify(status="ready")
    except Exception as exc:  # noqa: BLE001
        return jsonify(status="not ready", error=str(exc)), 503


@app.get("/orders")
def list_orders():
    with get_conn() as conn, conn.cursor() as cur:
        cur.execute("SELECT id, item, quantity, created_at FROM orders ORDER BY id DESC LIMIT 100")
        rows = cur.fetchall()
    return jsonify(
        [{"id": r[0], "item": r[1], "quantity": r[2], "created_at": r[3].isoformat()} for r in rows]
    )


@app.post("/orders")
def create_order():
    data = request.get_json(silent=True) or {}
    item = data.get("item")
    quantity = data.get("quantity")
    if not item or not isinstance(quantity, int) or quantity <= 0:
        return jsonify(error="'item' (string) and 'quantity' (positive integer) are required"), 400
    with get_conn() as conn, conn.cursor() as cur:
        cur.execute(
            "INSERT INTO orders (item, quantity) VALUES (%s, %s) RETURNING id", (item, quantity)
        )
        order_id = cur.fetchone()[0]
    return jsonify(id=order_id, item=item, quantity=quantity), 201


@app.get("/metrics")
def metrics():
    return Response(generate_latest(), mimetype=CONTENT_TYPE_LATEST)


if __name__ == "__main__":
    init_db()
    app.run(host="0.0.0.0", port=int(os.environ.get("PORT", "8080")))
