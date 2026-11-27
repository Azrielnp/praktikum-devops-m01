import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "src"))

from app import app


def test_health_status_code():
    client = app.test_client()
    resp = client.get("/health")
    assert resp.status_code == 200


def test_health_body():
    client = app.test_client()
    resp = client.get("/health")
    assert resp.get_json() == {"status": "ok"}


def test_index_service_name():
    client = app.test_client()
    resp = client.get("/")
    assert resp.get_json()["service"] == "sentra-digital-batam"
