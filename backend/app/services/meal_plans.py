"""7-day Indian meal plans: by AI within fixed targets, or from a built-in library when AI is off.

Portions and calories are typical home-cooked values (approximate, per serving), adapted from
the Indian Food Composition Tables (IFCT 2017, NIN) and common dietitian exchange lists.
"""
from __future__ import annotations

import json
from datetime import date, timedelta

from .allergies import allergen_words, found_allergens, meal_text

SLOTS = ("breakfast", "lunch", "snack", "dinner")
DAY_NAMES = ("Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday")
SLOT_SHARE = {"breakfast": 0.25, "lunch": 0.35, "snack": 0.10, "dinner": 0.30}

# (name, kcal, diet, tags). diet: veg | egg | non_veg | vegan (vegan items are also veg).
# tags: "low_gi" = fine for diabetes, "high_salt" = avoid with BP/heart/kidney, "fried".
MEALS = {
    "breakfast": [
        ("2 idli + sambar + coconut chutney", 300, "veg", {"low_gi"}),
        ("Ragi dosa + tomato chutney", 280, "vegan", {"low_gi"}),
        ("Pesarattu (moong dosa) + ginger chutney", 300, "vegan", {"low_gi"}),
        ("Vegetable upma + curd", 320, "veg", set()),
        ("Oats with milk + 1 fruit", 290, "veg", {"low_gi"}),
        ("2 egg omelette + 2 whole-wheat toast", 330, "egg", {"low_gi"}),
        ("Poha with peanuts + buttermilk", 310, "veg", set()),
        ("2 methi parathas + curd", 380, "veg", set()),
        ("Puri + aloo curry", 520, "veg", {"fried", "high_salt"}),
    ],
    "lunch": [
        ("2 rotis + dal + mixed vegetable curry + salad", 520, "vegan", {"low_gi"}),
        ("1 cup rice + sambar + beans poriyal + curd", 560, "veg", set()),
        ("Brown rice + rajma + cucumber salad", 540, "vegan", {"low_gi"}),
        ("Jowar roti + palak dal + cabbage fry", 500, "vegan", {"low_gi"}),
        ("Millet (korra) rice + rasam + vegetable kootu", 480, "vegan", {"low_gi"}),
        ("2 rotis + chicken curry + salad", 580, "non_veg", {"low_gi"}),
        ("1 cup rice + fish curry + vegetable", 590, "non_veg", set()),
        ("2 rotis + egg curry + salad", 540, "egg", {"low_gi"}),
        ("Chicken biryani + raita", 750, "non_veg", {"high_salt"}),
    ],
    "snack": [
        ("Roasted chana (30 g)", 120, "vegan", {"low_gi"}),
        ("1 apple or guava", 80, "vegan", {"low_gi"}),
        ("Sprouts chaat", 150, "vegan", {"low_gi"}),
        ("Buttermilk + handful of peanuts", 160, "veg", {"low_gi"}),
        ("Boiled egg + green tea", 90, "egg", {"low_gi"}),
        ("Sundal (boiled chickpeas)", 140, "vegan", {"low_gi"}),
        ("Samosa", 260, "veg", {"fried", "high_salt"}),
    ],
    "dinner": [
        ("2 rotis + paneer bhurji + salad", 480, "veg", {"low_gi"}),
        ("Vegetable khichdi + curd", 420, "veg", {"low_gi"}),
        ("2 phulkas + moong dal + bottle gourd curry", 400, "vegan", {"low_gi"}),
        ("Ragi mudde + dal + greens", 430, "vegan", {"low_gi"}),
        ("Vegetable oats upma + curd", 360, "veg", {"low_gi"}),
        ("2 rotis + grilled fish + vegetables", 460, "non_veg", {"low_gi"}),
        ("2 rotis + egg bhurji + salad", 440, "egg", {"low_gi"}),
        ("Dosa + chicken curry", 560, "non_veg", set()),
    ],
}

ALLOWED_DIETS = {
    "vegan": {"vegan"},
    "veg": {"vegan", "veg"},
    "eggetarian": {"vegan", "veg", "egg"},
    "non_veg": {"vegan", "veg", "egg", "non_veg"},
}


def _suitable(meal, diet: str, conditions: set[str]) -> bool:
    _, _, meal_diet, tags = meal
    if meal_diet not in ALLOWED_DIETS.get(diet, ALLOWED_DIETS["veg"]):
        return False
    if "diabetes" in conditions and "low_gi" not in tags:
        return False
    if conditions & {"hypertension", "heart_disease", "kidney_disease"} and "high_salt" in tags:
        return False
    if conditions & {"high_cholesterol", "heart_disease", "diabetes"} and "fried" in tags:
        return False
    return True


def _rule_day(targets: dict, diet: str, conds: set[str], words: dict, d: int, day: date) -> dict:
    """Day number [d] of the built-in plan, without any meal that contains an allergen."""
    meals = {}
    for slot in SLOTS:
        safe = [m for m in MEALS[slot] if not found_allergens(m[0], words)]
        options = [m for m in safe if _suitable(m, diet, conds)] or safe
        want = targets["calories_kcal"] * SLOT_SHARE[slot]
        if not options:  # every dish in the library has an allergen: never fall back to one
            avoid = ", ".join(sorted(words))
            meals[slot] = {"items": f"A home-cooked {slot} without {avoid} (ask your dietitian)", "kcal": round(want)}
            continue
        name, kcal, _, _ = options[d % len(options)]
        portion = max(0.75, min(1.5, round(want / kcal * 4) / 4))  # quarter steps
        label = name if portion == 1 else f"{name} ({portion:g}× portion)"
        meals[slot] = {"items": label, "kcal": round(kcal * portion)}
    return {"day": DAY_NAMES[day.weekday()], "date": day.isoformat(), "meals": meals,
            "total_kcal": sum(m["kcal"] for m in meals.values())}


def rule_based_plan(targets: dict, diet: str | None, conditions: list[str], start: date | None = None,
                    allergies: list[str] | None = None) -> dict:
    """A varied 7-day plan from the library, with portions scaled toward the calorie target."""
    conds = set(conditions or [])
    diet = diet or "veg"
    start = start or date.today()
    words = allergen_words(allergies)
    days = [_rule_day(targets, diet, conds, words, d, start + timedelta(days=d)) for d in range(7)]
    tips = ["Drink water through the day.", "Fill half the plate with vegetables.",
            "Prefer home-cooked food with less oil."]
    if "diabetes" in conds:
        tips.append("Eat at fixed times; avoid sweets, sweet drinks and white-rice-heavy meals.")
    if conds & {"hypertension", "heart_disease", "kidney_disease"}:
        tips.append("Avoid pickles, papad, chips and extra salt at the table.")
    if words:
        tips.append(f"Always check packaged foods for {', '.join(sorted(words))}.")
    return {"days": days, "tips": tips, "allergies_checked": sorted(words)}


def apply_allergy_check(plan: dict, targets: dict, profile: dict, start: date | None = None) -> tuple[dict, int]:
    """Replaces every AI day that has a meal with one of the user's allergens by a safe built-in day.

    Returns (plan, number of days replaced). More than 3 unsafe days: the whole built-in plan."""
    allergies = profile.get("allergies") or []
    words = allergen_words(allergies)
    plan = {**plan, "allergies_checked": sorted(words)}
    if not words:
        return plan, 0
    start = start or date.today()
    conds = set(profile.get("conditions") or [])
    diet = profile.get("diet_type") or "veg"
    days, replaced, found = [], 0, set()
    for i, day in enumerate(plan["days"]):
        hits = {a for m in day["meals"].values() for a in found_allergens(meal_text(m), words)}
        if hits:
            found |= hits
            replaced += 1
            days.append(_rule_day(targets, diet, conds, words, i, date.fromisoformat(day["date"])))
        else:
            days.append(day)
    if replaced > 3:
        return rule_based_plan(targets, diet, list(conds), start, allergies), replaced
    if replaced:
        note = f"{replaced} day(s) were replaced because a meal contained {', '.join(sorted(found))}."
        plan = {**plan, "days": days, "tips": [note, *plan.get("tips", [])][:6]}
    return plan, replaced


PLAN_SYSTEM = """You are a careful Indian dietitian assistant inside a health app.
Create a 7-day meal plan as JSON only:
{"days": [{"day": "Monday", "meals": {"breakfast": {"items": "...", "kcal": 300,
  "contains": ["rice", "urad dal", "coconut"]}, "lunch": {...}, "snack": {...}, "dinner": {...}}}],
 "tips": ["...", "..."]}
Rules:
- Use everyday Indian home foods suited to the stated region, with portions (e.g. "2 rotis").
- Stay within the given daily targets: each day's kcal within 10% of the calorie target, and respect
  the sodium, sugar and protein limits.
- Follow the diet type strictly (vegetarian means no egg, meat or fish).
- Never include anything listed in allergies, not even as a side, chutney, garnish or cooking fat.
- "contains" lists every main ingredient of the meal in plain English words (e.g. "peanut",
  "milk", "wheat", "egg"), even when the meal is written in Telugu or Hindi.
- Respect the food-medicine cautions given.
- Do not mention medicines doses or suggest changing medicines. At most 5 short tips."""


def build_plan_prompt(targets: dict, profile: dict, abnormal_values: list[dict], cautions: list[dict],
                      language: str = "en") -> str:
    """Only non-identifying facts go to the AI: no name, phone or address."""
    facts = {
        "age": targets["age"],
        "sex": profile.get("sex"),
        "diet_type": profile.get("diet_type") or "veg",
        "region": "South India (Andhra Pradesh)",
        "conditions": profile.get("conditions") or [],
        "allergies": profile.get("allergies") or [],
        "daily_targets": {k: targets[k] for k in ("calories_kcal", "protein_g", "carbs_g", "fat_g", "fibre_g",
                                                  "sodium_mg_max", "added_sugar_g_max")},
        "recent_abnormal_test_results": abnormal_values[:10],
        "food_medicine_cautions": [c["advice"] for c in cautions],
    }
    lang = {"te": "Telugu", "hi": "Hindi"}.get(language, "English")
    return (f"Patient facts:\n{json.dumps(facts, indent=1, default=str)}\n\n"
            f"Write the meal names and tips in {lang} (food names may stay in common usage).")


def clean_plan(raw, calorie_target: int | None = None, start: date | None = None) -> dict:
    """Validate the AI's plan; raises ValueError if it is unusable.

    With calorie_target, the plan's average day must be within 25% of it: the AI does not
    get to decide how much the user eats."""
    if not isinstance(raw, dict) or not isinstance(raw.get("days"), list):
        raise ValueError("plan has no days")
    start = start or date.today()
    days = []
    for d in raw["days"][:7]:
        if not isinstance(d, dict) or not isinstance(d.get("meals"), dict):
            continue
        meals = {}
        for slot in SLOTS:
            m = d["meals"].get(slot)
            if isinstance(m, dict) and isinstance(m.get("items"), str) and m["items"].strip():
                kcal = m.get("kcal")
                contains = [str(c).strip()[:40] for c in m.get("contains") or [] if isinstance(c, str) and c.strip()]
                meals[slot] = {"items": m["items"].strip()[:200],
                               "kcal": int(kcal) if isinstance(kcal, (int, float)) and 0 < kcal < 2500 else None,
                               "contains": contains[:15]}
        if len(meals) >= 3:
            day = start + timedelta(days=len(days))  # real dates, whatever the AI called the days
            days.append({"day": DAY_NAMES[day.weekday()], "date": day.isoformat(), "meals": meals,
                         "total_kcal": sum(m["kcal"] or 0 for m in meals.values()) or None})
    if len(days) < 5:
        raise ValueError("plan has too few usable days")
    totals = [d["total_kcal"] for d in days if d["total_kcal"]]
    if calorie_target and totals:
        average = sum(totals) / len(totals)
        if abs(average - calorie_target) > 0.25 * calorie_target:
            raise ValueError("plan calories are far from the target")
    tips = [t.strip()[:200] for t in raw.get("tips") or [] if isinstance(t, str) and t.strip()][:5]
    return {"days": days, "tips": tips}
