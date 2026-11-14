import io
import json
import os
import tempfile
import uuid

_tmp = tempfile.mkdtemp(prefix="ecoguard-test-")
os.environ.update({
    "ECOGUARD_DATABASE_URL": f"sqlite:///{_tmp}/test.db", "ECOGUARD_MEDIA_DIR": f"{_tmp}/media",
    "ECOGUARD_PASSWORD_ITERATIONS": "1000", "ECOGUARD_SEED_DEMO": "true", "ECOGUARD_AI_API_KEY": "",
    "ECOGUARD_ANONYMOUS_REPORTS_PER_HOUR": "1000",
})

import pytest  # noqa: E402
from fastapi.testclient import TestClient  # noqa: E402
from PIL import Image  # noqa: E402

from app.main import app  # noqa: E402
from app.seed import DEMO_PASSWORD, PROVISIONAL_RWIZI  # noqa: E402
from app.services import ai  # noqa: E402


class FakeVision:
    """Stands in for the hosted model so tests are deterministic and offline."""
    def __init__(self):
        self.result = ai.Screening("done", "construction", 0.92, "A wall under construction near water.", [], "fake")

    def classify(self, image, mime, hint):
        return self.result


@pytest.fixture(scope="session")
def client():
    with TestClient(app) as c:
        yield c


@pytest.fixture
def vision():
    fake = FakeVision()
    ai.set_classifier(fake)
    yield fake
    ai.set_classifier(None)


def photo_bytes(colour=(90, 140, 90)) -> bytes:
    out = io.BytesIO()
    Image.new("RGB", (64, 48), colour).save(out, "JPEG")
    return out.getvalue()


def login(client, email) -> dict:
    r = client.post("/api/v1/auth/login", json={"identifier": email, "password": DEMO_PASSWORD})
    assert r.status_code == 200, r.text
    return {"Authorization": f"Bearer {r.json()['access_token']}"}


def send_report(client, headers=None, near_river=True, **extra):
    lat, lng = PROVISIONAL_RWIZI[4]
    payload = {"id": str(uuid.uuid4()), "lat": lat + (0.0003 if near_river else 0.02), "lng": lng,
               "accuracy_m": 8, "captured_at": "2026-11-13T09:00:00Z", "device_id": "device-1", **extra}
    r = client.post("/api/v1/reports", data={"payload": json.dumps(payload)},
                    files={"photo": ("p.jpg", photo_bytes(), "image/jpeg")}, headers=headers or {})
    return r, payload
