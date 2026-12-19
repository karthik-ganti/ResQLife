import pytest

from app import create_app
from app import llm


@pytest.fixture
def client():
    def fake_verifier(token):
        return {"id": "user-1", "email": "a@b.c"} if token == "good" else None

    app = create_app({"TESTING": True, "TOKEN_VERIFIER": fake_verifier})
    return app.test_client()


def test_health_is_public(client):
    assert client.get("/health").get_json()["status"] == "ok"


def test_api_needs_a_token(client):
    assert client.post("/api/nutrition/targets", json={}).status_code == 401
    bad = client.post("/api/nutrition/targets", json={}, headers={"Authorization": "Bearer nope"})
    assert bad.status_code == 401


def test_nutrition_targets(client):
    body = {"sex": "female", "age": 30, "height_cm": 160, "weight_kg": 60, "conditions": ["diabetes"]}
    res = client.post("/api/nutrition/targets", json=body, headers={"Authorization": "Bearer good"})
    assert res.status_code == 200
    data = res.get_json()
    assert data["bmr_kcal"] == 1289
    assert data["added_sugar_g_max"] == 0


def test_nutrition_targets_bad_input(client):
    res = client.post("/api/nutrition/targets", json={"sex": "female"},
                      headers={"Authorization": "Bearer good"})
    assert res.status_code == 400
    assert "age" in res.get_json()["error"]


def test_llm_falls_back_to_second_provider(monkeypatch):
    def broken(req):
        raise RuntimeError("429 rate limited")

    monkeypatch.setattr(llm, "PROVIDERS", [("gemini", broken), ("groq", lambda req: '{"ok": true}')])
    result = llm.ask_llm("hi", json_output=True)
    assert result.provider == "groq"
    assert result.json() == {"ok": True}


def test_llm_reports_when_all_providers_fail(monkeypatch):
    def broken(req):
        raise RuntimeError("down")

    monkeypatch.setattr(llm, "PROVIDERS", [("gemini", broken), ("groq", broken)])
    with pytest.raises(llm.LLMUnavailable, match="gemini: down; groq: down"):
        llm.ask_llm("hi")


def test_llm_json_tolerates_code_fence():
    assert llm.LLMResult('```json\n{"a": 1}\n```', "gemini").json() == {"a": 1}


def test_cors_for_local_web_build_only():
    from app import create_app
    client = create_app({"TESTING": True}).test_client()
    pre = client.options("/api/nutrition/targets", headers={"Origin": "http://localhost:53172"})
    assert pre.status_code == 204
    assert pre.headers["Access-Control-Allow-Origin"] == "http://localhost:53172"
    other = client.options("/api/nutrition/targets", headers={"Origin": "https://evil.example"})
    assert "Access-Control-Allow-Origin" not in other.headers
