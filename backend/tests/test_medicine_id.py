import base64
import json

import pytest

from app import create_app, llm
from app.llm import LLMUnavailable
from app.services.medicine_id import candidates_from_read, clean_read
from scripts.import_medicines import catalog_rows, usage_index

AUTH = {"Authorization": "Bearer good"}
PHOTO = base64.b64encode(b"\xff\xd8" + b"x" * 5000).decode()


class FakeProfiles:
    def __init__(self, consent=True):
        self.consent = consent

    def get_profile(self, user_id):
        return {"ai_consent": self.consent}


class FakeCatalog:
    def __init__(self):
        self.asked = None

    def match(self, candidates, limit=5):
        self.asked = candidates
        return [{"id": 1, "name": "Dolo 650 Tablet", "composition": "Paracetamol (650mg)", "score": 0.7}]


def client_for(consent=True, catalog=None):
    app = create_app({
        "TESTING": True,
        "TOKEN_VERIFIER": lambda t: {"id": "user-1"} if t == "good" else None,
        "REPORT_STORE": FakeProfiles(consent),
        "CATALOG": catalog or FakeCatalog(),
    })
    return app.test_client()


AI_READ = {"is_medicine_pack": True, "brand_name": "DOLO 650", "strength": "650 mg",
           "composition": "Paracetamol IP 650 mg", "form": "Tablet", "manufacturer": "Micro Labs",
           "expiry": "2027-08", "batch": "DOBS3975", "confidence": "high"}


def test_clean_read_drops_bad_fields():
    read = clean_read({**AI_READ, "form": "pill", "expiry": "08/2027", "batch": None, "confidence": "sure",
                       "manufacturer": "unknown", "brand_name": "  Dolo   650 "})
    assert read["brand_name"] == "Dolo 650"
    assert read["form"] is None and read["expiry"] is None and read["batch"] is None
    assert read["manufacturer"] is None and read["confidence"] == "low"
    with pytest.raises(ValueError):
        clean_read(["not", "a", "dict"])


def test_candidates_avoid_repeating_strength():
    assert candidates_from_read(clean_read(AI_READ)) == ["DOLO 650", "Paracetamol IP 650 mg"]
    read = clean_read({"brand_name": "Pan", "strength": "40 mg", "composition": None})
    assert candidates_from_read(read) == ["Pan 40", "Pan"]
    assert candidates_from_read(clean_read({"is_medicine_pack": False})) == []


def test_identify_reads_and_matches(monkeypatch):
    seen = {}

    def fake_llm(prompt, **kw):
        seen.update(kw)
        return llm.LLMResult(json.dumps(AI_READ), "gemini")

    monkeypatch.setattr("app.routes.ask_llm", fake_llm)
    cat = FakeCatalog()
    res = client_for(catalog=cat).post("/api/medicines/identify", headers=AUTH,
                                       json={"image": PHOTO, "mime": "image/jpeg"})
    assert res.status_code == 200
    body = res.get_json()
    assert body["read"]["form"] == "tablet" and body["matches"][0]["name"] == "Dolo 650 Tablet"
    assert cat.asked[0] == "DOLO 650"
    assert seen["file_mime"] == "image/jpeg" and seen["file_bytes"].startswith(b"\xff\xd8")


def test_identify_not_a_pack_skips_catalog(monkeypatch):
    monkeypatch.setattr("app.routes.ask_llm",
                        lambda *a, **k: llm.LLMResult('{"is_medicine_pack": false}', "gemini"))
    cat = FakeCatalog()
    body = client_for(catalog=cat).post("/api/medicines/identify", headers=AUTH, json={"image": PHOTO}).get_json()
    assert body["matches"] == [] and cat.asked is None


def test_identify_guards(monkeypatch):
    monkeypatch.setattr("app.routes.ask_llm", lambda *a, **k: pytest.fail("AI must not be called"))
    assert client_for(consent=False).post("/api/medicines/identify", headers=AUTH,
                                          json={"image": PHOTO}).status_code == 403
    assert client_for().post("/api/medicines/identify", headers=AUTH, json={}).status_code == 400
    assert client_for().post("/api/medicines/identify", headers=AUTH,
                             json={"image": "%%%not base64"}).status_code == 400
    assert client_for().post("/api/medicines/identify", headers=AUTH,
                             json={"image": PHOTO, "mime": "application/pdf"}).status_code == 400
    assert client_for().post("/api/medicines/identify", json={"image": PHOTO}).status_code == 401


def test_identify_ai_down(monkeypatch):
    def down(*a, **k):
        raise LLMUnavailable("x")

    monkeypatch.setattr("app.routes.ask_llm", down)
    assert client_for().post("/api/medicines/identify", headers=AUTH, json={"image": PHOTO}).status_code == 503


def test_import_maps_kaggle_columns():
    az = [
        {"id": "1", "name": "Dolo 650 Tablet", "price(₹)": "30", "Is_discontinued": "FALSE",
         "manufacturer_name": "Micro Labs Ltd", "type": "allopathy", "pack_size_label": "strip of 15 tablets",
         "short_composition1": "Paracetamol (650mg) ", "short_composition2": ""},
        {"id": "2", "name": "Dolo 650 Tablet", "Is_discontinued": "FALSE"},  # duplicate
        {"id": "3", "name": "Old Tablet", "Is_discontinued": "TRUE"},
        {"id": "4", "name": "", "Is_discontinued": "FALSE"},
        {"id": "5", "name": "Augmentin 625 Duo Tablet", "Is_discontinued": "FALSE",
         "short_composition1": "Amoxycillin (500mg)", "short_composition2": " Clavulanic Acid (125mg)"},
    ]
    usage = usage_index([{"name": "DOLO 650 TABLET", "use0": "Pain relief", "use1": "Fever",
                          "sideEffect0": "Nausea", "sideEffect1": "nausea"}])
    rows = list(catalog_rows(az, usage))
    assert [r["name"] for r in rows] == ["Dolo 650 Tablet", "Augmentin 625 Duo Tablet"]
    assert rows[0]["composition"] == "Paracetamol (650mg)" and rows[0]["manufacturer"] == "Micro Labs Ltd"
    assert rows[0]["uses"] == "Pain relief, Fever" and rows[0]["side_effects"] == "Nausea"
    assert rows[1]["composition"] == "Amoxycillin (500mg) + Clavulanic Acid (125mg)"
    assert rows[1]["uses"] is None
