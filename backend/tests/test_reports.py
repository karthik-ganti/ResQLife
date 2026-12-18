import json

import pytest

from app import create_app, llm
from app.services.reports import clean_extraction, flag_for, to_number

AUTH = {"Authorization": "Bearer good"}


class FakeStore:
    def __init__(self, consent=True, mime="image/jpeg"):
        self.reports = {"r1": {"id": "r1", "user_id": "user-1", "file_path": "user-1/a.jpg",
                               "mime_type": mime, "report_type": "lab", "report_date": None}}
        self.consent = consent
        self.saved = None
        self.failed = False

    def get_report(self, report_id, user_id):
        r = self.reports.get(report_id)
        return r if r and r["user_id"] == user_id else None

    def get_profile(self, user_id):
        return {"ai_consent": self.consent, "preferred_language": "te"}

    def download(self, path):
        return b"fake image bytes"

    def save_analysis(self, report, result):
        self.saved = result

    def mark_failed(self, report):
        self.failed = True


def make_client(store):
    app = create_app({
        "TESTING": True,
        "TOKEN_VERIFIER": lambda t: {"id": "user-1", "email": "x@y.z"} if t == "good" else None,
        "REPORT_STORE": store,
    })
    return app.test_client()


AI_REPLY = {
    "summary": "Your sugar is a little high.",
    "report_date": "2026-12-01",
    "values": [
        {"test_name": "HbA1c", "value": "7.2", "unit": "%", "ref_low": 4, "ref_high": 5.6, "flag": "normal"},
        {"test_name": "HIV", "value": "Non-reactive"},
        {"test_name": "", "value": 1},
        "garbage",
    ],
    "medicines": [{"name": "Metformin 500", "times_per_day": 2}],
}


def test_analyze_saves_cleaned_values(monkeypatch):
    seen = {}

    def fake_llm(prompt, **kw):
        seen.update(kw, prompt=prompt)
        return llm.LLMResult(json.dumps(AI_REPLY), "gemini")

    monkeypatch.setattr("app.routes.ask_llm", fake_llm)
    store = FakeStore()
    res = make_client(store).post("/api/reports/r1/analyze", headers=AUTH)
    assert res.status_code == 200
    body = res.get_json()
    assert body["values"][0]["flag"] == "high"  # recomputed: 7.2 > 5.6, model said "normal"
    assert body["values"][1]["value_text"] == "Non-reactive"
    assert len(body["values"]) == 2
    assert body["medicines"] == []  # lab report: medicines ignored
    assert store.saved["report_date"] == "2026-12-01"
    assert seen["file_mime"] == "image/jpeg" and "Telugu" in seen["prompt"]


def test_analyze_requires_consent_and_ownership(monkeypatch):
    monkeypatch.setattr("app.routes.ask_llm", lambda *a, **k: pytest.fail("AI must not be called"))
    assert make_client(FakeStore(consent=False)).post("/api/reports/r1/analyze", headers=AUTH).status_code == 403
    assert make_client(FakeStore()).post("/api/reports/other/analyze", headers=AUTH).status_code == 404
    assert make_client(FakeStore()).post("/api/reports/r1/analyze").status_code == 401


def test_analyze_handles_ai_outage_and_bad_json(monkeypatch):
    def down(*a, **k):
        raise llm.LLMUnavailable("all down")

    store = FakeStore()
    monkeypatch.setattr("app.routes.ask_llm", down)
    assert make_client(store).post("/api/reports/r1/analyze", headers=AUTH).status_code == 503
    assert store.failed

    store = FakeStore()
    monkeypatch.setattr("app.routes.ask_llm", lambda *a, **k: llm.LLMResult("not json", "groq"))
    assert make_client(store).post("/api/reports/r1/analyze", headers=AUTH).status_code == 422
    assert store.failed


def test_rejects_unsupported_file_types(monkeypatch):
    monkeypatch.setattr("app.routes.ask_llm", lambda *a, **k: pytest.fail("AI must not be called"))
    res = make_client(FakeStore(mime="text/plain")).post("/api/reports/r1/analyze", headers=AUTH)
    assert res.status_code == 400


def test_prescription_medicines_are_validated():
    raw = {"summary": "ok", "medicines": [
        {"name": "Pan 40", "times_per_day": "1", "duration_days": 10},
        {"name": "X", "times_per_day": 50, "duration_days": 9999},
        {"dosage": "no name"},
    ]}
    meds = clean_extraction(raw, "prescription")["medicines"]
    assert meds[0] == {"name": "Pan 40", "dosage": None, "times_per_day": 1, "duration_days": 10,
                       "instructions": None}
    assert meds[1]["times_per_day"] is None and meds[1]["duration_days"] is None
    assert len(meds) == 2


def test_helpers():
    assert to_number("5,600") == 5600
    assert to_number("< 5.6") == 5.6
    assert to_number(True) is None and to_number("abc") is None
    assert flag_for(3, 4, 6) == "low" and flag_for(5, 4, 6) == "normal" and flag_for(5, None, None) is None
    assert clean_extraction({"report_date": "2999-01-01"}, "lab")["report_date"] is None
    with pytest.raises(ValueError):
        clean_extraction(["not", "a", "dict"], "lab")
