import json
from datetime import date

import pytest

from app import create_app, llm
from app.llm import LLMUnavailable
from app.services.interactions import interactions_for
from app.services.meal_plans import MEALS, build_plan_prompt, clean_plan, rule_based_plan
from app.services.nutrition import NutritionInput, compute_targets

AUTH = {"Authorization": "Bearer good"}
PROFILE = {"ai_consent": True, "preferred_language": "en", "sex": "female", "date_of_birth": "1975-06-01",
           "height_cm": 158, "weight_kg": 70, "activity_level": "light", "diet_type": "veg",
           "conditions": ["diabetes", "hypertension"], "allergies": ["peanut"],
           "full_name": "Should Not Leak", "phone": "9999999999"}


def targets_for(profile=PROFILE):
    return compute_targets(NutritionInput.from_dict(profile))


class FakeNutritionStore:
    def __init__(self, profile=None, cached=None):
        self.profile = dict(PROFILE if profile is None else profile)
        self.cached = cached
        self.saved = None

    def get_profile(self, user_id):
        return self.profile

    def medicine_names(self, user_id):
        return ["Glycomet 500 Metformin", "Telma 40 Telmisartan", "Paracetamol"]

    def abnormal_values(self, user_id):
        return [{"test": "HbA1c", "result": 7.4, "unit": "%", "flag": "high"}]

    def latest_plan(self, user_id):
        return self.cached

    def save_plan(self, user_id, targets, plan, source, valid_until):
        self.saved = {"targets": targets, "plan": plan, "source": source, "valid_until": valid_until}
        return self.saved


def client_for(store):
    app = create_app({
        "TESTING": True,
        "TOKEN_VERIFIER": lambda t: {"id": "user-1"} if t == "good" else None,
        "NUTRITION_STORE": store,
    })
    return app.test_client()


def ai_plan(kcal_per_meal=400):
    meal = {"items": "2 rotis + dal", "kcal": kcal_per_meal}
    return {"days": [{"day": "Someday", "meals": {s: meal for s in ("breakfast", "lunch", "snack", "dinner")}}
                     for _ in range(7)],
            "tips": ["Walk daily", "", 5]}


# --- built-in plan ------------------------------------------------------------

def test_rule_plan_respects_diet_and_conditions():
    t = targets_for()
    plan = rule_based_plan(t, "veg", ["diabetes", "hypertension"], date(2026, 12, 21))
    assert len(plan["days"]) == 7
    assert plan["days"][0]["day"] == "Monday" and plan["days"][0]["date"] == "2026-12-21"
    names = {m["items"] for d in plan["days"] for m in d["meals"].values()}
    banned = {n for slot in MEALS.values() for n, _, diet, tags in slot
              if diet in ("egg", "non_veg") or "low_gi" not in tags or "high_salt" in tags}
    assert not any(b in name for name in names for b in banned)
    assert any("diabetes" in tip.lower() or "sweets" in tip for tip in plan["tips"])


def test_rule_plan_scales_toward_calorie_target():
    big = {**targets_for(), "calories_kcal": 2800}
    small = {**targets_for(), "calories_kcal": 1300}
    avg = lambda p: sum(d["total_kcal"] for d in p["days"]) / 7  # noqa: E731
    assert avg(rule_based_plan(big, "non_veg", [])) > avg(rule_based_plan(small, "non_veg", []))


# --- AI plan checks -----------------------------------------------------------

def test_clean_plan_uses_real_dates_and_drops_bad_tips():
    plan = clean_plan(ai_plan(), 1600, date(2026, 12, 23))
    assert plan["days"][0]["day"] == "Wednesday" and plan["days"][6]["date"] == "2026-12-29"
    assert plan["days"][0]["total_kcal"] == 1600
    assert plan["tips"] == ["Walk daily"]


@pytest.mark.parametrize("raw", [None, {}, {"days": "x"}, {"days": [{"meals": {}}] * 7}])
def test_clean_plan_rejects_garbage(raw):
    with pytest.raises(ValueError):
        clean_plan(raw)


def test_clean_plan_rejects_far_off_calories():
    with pytest.raises(ValueError):
        clean_plan(ai_plan(kcal_per_meal=900), 1600)  # 3600 kcal a day


def test_prompt_has_no_identity():
    prompt = build_plan_prompt(targets_for(), PROFILE, [], interactions_for(["Glycomet"]), "te")
    assert "Should Not Leak" not in prompt and "9999999999" not in prompt
    assert "peanut" in prompt and "Telugu" in prompt and "Metformin" in prompt


def test_interactions_match_brand_and_generic():
    found = interactions_for(["Thyronorm 50", "Atorvastatin 10", "Paracetamol"])
    assert [f["medicine"] for f in found] == ["Thyronorm 50", "Atorvastatin 10"]


# --- route ----------------------------------------------------------------------

def test_plan_route_ai_success(monkeypatch):
    seen = {}

    per_meal = targets_for({**PROFILE, "goal": "lose"})["calories_kcal"] // 4

    def fake_llm(prompt, **kw):
        seen["prompt"] = prompt
        return llm.LLMResult(json.dumps(ai_plan(per_meal)), "gemini")

    monkeypatch.setattr("app.routes.ask_llm", fake_llm)
    store = FakeNutritionStore()
    res = client_for(store).post("/api/nutrition/plan", headers=AUTH, json={"goal": "lose"})
    assert res.status_code == 200
    body = res.get_json()
    assert body["source"] == "ai" and body["provider"] == "gemini"
    assert body["targets"]["goal"] == "lose"
    assert {c["medicine"] for c in body["cautions"]} == {"Glycomet 500 Metformin", "Telma 40 Telmisartan"}
    assert store.saved["source"] == "ai"
    assert "HbA1c" in seen["prompt"] and "Should Not Leak" not in seen["prompt"]


def test_plan_route_falls_back_when_ai_down(monkeypatch):
    def down(*a, **k):
        raise LLMUnavailable("all providers failed")

    monkeypatch.setattr("app.routes.ask_llm", down)
    store = FakeNutritionStore()
    body = client_for(store).post("/api/nutrition/plan", headers=AUTH).get_json()
    assert body["source"] == "rules" and len(body["plan"]["days"]) == 7


def test_plan_route_no_ai_without_consent(monkeypatch):
    monkeypatch.setattr("app.routes.ask_llm", lambda *a, **k: pytest.fail("AI must not be called"))
    store = FakeNutritionStore({**PROFILE, "ai_consent": False})
    body = client_for(store).post("/api/nutrition/plan", headers=AUTH).get_json()
    assert body["source"] == "rules"


def test_plan_route_reuses_cached_plan(monkeypatch):
    monkeypatch.setattr("app.routes.ask_llm", lambda *a, **k: pytest.fail("AI must not be called"))
    t = targets_for()
    cached = {"targets": t, "plan": {"days": [], "tips": [], "allergies_checked": ["peanut"]}, "source": "ai",
              "valid_until": "2999-01-01"}
    store = FakeNutritionStore(cached=cached)
    body = client_for(store).post("/api/nutrition/plan", headers=AUTH).get_json()
    assert body["source"] == "ai" and store.saved is None


def test_plan_route_ignores_cache_when_goal_changes(monkeypatch):
    monkeypatch.setattr("app.routes.ask_llm", lambda *a, **k: llm.LLMResult(json.dumps(ai_plan()), "groq"))
    cached = {"targets": targets_for(), "plan": {"days": [], "tips": []}, "source": "ai",
              "valid_until": "2999-01-01"}
    store = FakeNutritionStore(cached=cached)
    client_for(store).post("/api/nutrition/plan", headers=AUTH, json={"goal": "lose"})
    assert store.saved is not None


def test_plan_route_needs_complete_profile():
    store = FakeNutritionStore({"ai_consent": True, "sex": "male"})
    res = client_for(store).post("/api/nutrition/plan", headers=AUTH)
    assert res.status_code == 400 and "profile" in res.get_json()["error"]


def test_plan_route_requires_login():
    assert client_for(FakeNutritionStore()).post("/api/nutrition/plan").status_code == 401


# --- allergies -------------------------------------------------------------------

from app.services.allergies import allergen_words, checked_labels, found_allergens  # noqa: E402
from app.services.meal_plans import apply_allergy_check  # noqa: E402


def test_allergen_names_in_four_forms():
    w = allergen_words(["Peanuts", "milk", "egg", "Mustard"])
    assert set(w) == {"peanut", "milk", "egg", "mustard"}
    assert found_allergens("Poha with groundnuts", w) == ["peanut"]
    assert found_allergens("2 పెసర దోశ మరియు పల్లీ చట్నీ", w) == ["peanut"]
    assert found_allergens("मूंगफली चाट", w) == ["peanut"]
    assert found_allergens("Idli with sambar and a glass of buttermilk", w) == ["milk"]
    assert found_allergens("Brinjal (eggplant) curry", w) == []  # "egg" is a whole word only
    assert found_allergens("Mustard greens saag", w) == ["mustard"]  # unknown allergy: the word itself
    assert allergen_words(["", "  "]) == {}
    assert checked_labels(["Peanut", "groundnut"]) == ["peanut"]


def test_built_in_plan_avoids_allergens():
    t = targets_for()
    plan = rule_based_plan(t, "veg", [], date(2026, 12, 21), ["peanut", "milk", "gluten"])
    words = allergen_words(["peanut", "milk", "gluten"])
    for d in plan["days"]:
        for m in d["meals"].values():
            assert not found_allergens(m["items"], words), m["items"]
    assert plan["allergies_checked"] == ["gluten", "milk", "peanut"]
    assert any("packaged" in tip for tip in plan["tips"])


def test_built_in_plan_never_falls_back_to_an_allergen():
    # Allergic to rice too: some slots have no safe dish left, so a placeholder is used.
    plan = rule_based_plan(targets_for(), "veg", [], date(2026, 12, 21),
                           ["rice", "milk", "gluten", "peanut", "oats", "chana", "dosa", "idli"])
    words = allergen_words(["rice", "milk", "gluten", "peanut", "oats", "chana", "dosa", "idli"])
    for d in plan["days"]:
        for m in d["meals"].values():
            assert not found_allergens(m["items"], words) or "without" in m["items"], m["items"]


def _ai_plan_with(meal_items_by_day):
    days = []
    for i, items in enumerate(meal_items_by_day):
        meals = {s: {"items": items if s == "lunch" else "Ragi dosa", "kcal": 400,
                     "contains": ["peanut"] if "peanut" in items else ["ragi"]}
                 for s in ("breakfast", "lunch", "snack", "dinner")}
        days.append({"day": "x", "date": f"2026-12-{21 + i}", "meals": meals, "total_kcal": 1600})
    return {"days": days, "tips": ["Walk daily"]}


def test_unsafe_ai_days_are_replaced():
    profile = {**PROFILE, "allergies": ["peanut"]}
    raw = _ai_plan_with(["Rice and dal"] * 5 + ["Veg pulao with peanut chutney", "Rice and dal"])
    plan, replaced = apply_allergy_check(raw, targets_for(), profile, date(2026, 12, 21))
    assert replaced == 1
    assert "peanut" not in str(plan["days"][5]["meals"]).lower()
    assert plan["days"][5]["date"] == "2026-12-26"
    assert plan["tips"][0].startswith("1 day(s) were replaced")
    assert plan["days"][0]["meals"]["lunch"]["items"] == "Rice and dal"  # safe days kept


def test_allergen_found_through_english_contains_list():
    profile = {**PROFILE, "allergies": ["peanut"]}
    raw = _ai_plan_with(["Rice and dal"] * 7)
    raw["days"][2]["meals"]["snack"] = {"items": "ఉడికించిన గింజలు", "kcal": 150, "contains": ["Peanut"]}
    plan, replaced = apply_allergy_check(raw, targets_for(), profile, date(2026, 12, 21))
    assert replaced == 1


def test_many_unsafe_days_use_built_in_plan(monkeypatch):
    profile = {**PROFILE, "allergies": ["peanut"]}
    raw = _ai_plan_with(["Peanut rice"] * 7)
    plan, replaced = apply_allergy_check(raw, targets_for(), profile, date(2026, 12, 21))
    assert replaced == 7 and "peanut" not in str(plan["days"]).lower()


def test_plan_route_replaces_unsafe_ai_meals(monkeypatch):
    per_meal = targets_for()["calories_kcal"] // 4
    reply = ai_plan(per_meal)
    reply["days"][1]["meals"]["breakfast"] = {"items": "Poha with peanuts", "kcal": per_meal}
    monkeypatch.setattr("app.routes.ask_llm", lambda *a, **k: llm.LLMResult(json.dumps(reply), "gemini"))
    store = FakeNutritionStore()  # PROFILE is allergic to peanut
    body = client_for(store).post("/api/nutrition/plan", headers=AUTH).get_json()
    assert body["source"] == "ai"
    assert "peanut" not in json.dumps(body["plan"]["days"]).lower()
    assert body["plan"]["allergies_checked"] == ["peanut"]


def test_cached_plan_rebuilt_when_allergies_change(monkeypatch):
    monkeypatch.setattr("app.routes.ask_llm", lambda *a, **k: llm.LLMResult(json.dumps(ai_plan(400)), "groq"))
    cached = {"targets": targets_for(), "plan": {"days": [], "tips": [], "allergies_checked": []},
              "source": "ai", "valid_until": "2999-01-01"}
    store = FakeNutritionStore(cached=cached)  # profile now lists peanut
    client_for(store).post("/api/nutrition/plan", headers=AUTH)
    assert store.saved is not None
