from unittest.mock import MagicMock, patch

import pytest

import app as orders_app


@pytest.fixture
def client():
    orders_app.app.config["TESTING"] = True
    return orders_app.app.test_client()


def test_health_ok(client):
    resp = client.get("/health")
    assert resp.status_code == 200
    assert resp.get_json()["status"] == "ok"


def test_ready_fails_when_db_down(client):
    with patch.object(orders_app, "get_conn", side_effect=Exception("db down")):
        resp = client.get("/ready")
    assert resp.status_code == 503


def test_ready_ok_when_db_up(client):
    with patch.object(orders_app, "get_conn", return_value=MagicMock()):
        resp = client.get("/ready")
    assert resp.status_code == 200


def test_create_order_validates_input(client):
    resp = client.post("/orders", json={"item": "book", "quantity": 0})
    assert resp.status_code == 400


def test_metrics_exposed(client):
    client.get("/health")
    resp = client.get("/metrics")
    assert resp.status_code == 200
    assert b"http_requests_total" in resp.data
