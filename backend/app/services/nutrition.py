"""Daily nutrition targets, computed with plain formulas (no AI needed).

The AI meal-plan step later receives these numbers as hard limits, so the AI never
decides calories or condition rules on its own.

Sources for the rules:
- BMR: Mifflin-St Jeor equation.
- BMI categories: WHO Asia-Pacific cut-offs (used by ICMR for Indians).
- Protein: ICMR-NIN 2020 RDA, 0.83 g per kg body weight for adults.
- Salt: WHO, under 5 g salt (2,000 mg sodium) a day; 1,500 mg for high blood pressure.
- Added sugar: WHO, under 5% of energy (about 25 g).
- Fibre: 14 g per 1,000 kcal.
"""
from __future__ import annotations

from dataclasses import dataclass
from datetime import date

ACTIVITY_FACTORS = {
    "sedentary": 1.2,
    "light": 1.375,
    "moderate": 1.55,
    "active": 1.725,
    "very_active": 1.9,
}
GOAL_ADJUSTMENT = {"lose": -500, "maintain": 0, "gain": 300}
MIN_CALORIES = {"male": 1500, "female": 1200, "other": 1200}

KNOWN_CONDITIONS = {
    "diabetes", "hypertension", "high_cholesterol", "heart_disease",
    "kidney_disease", "thyroid", "pregnancy", "anemia",
}


@dataclass
class NutritionInput:
    sex: str                      # male | female | other
    age: int
    height_cm: float
    weight_kg: float
    activity_level: str = "sedentary"
    goal: str = "maintain"        # lose | maintain | gain
    conditions: tuple[str, ...] = ()

    @classmethod
    def from_dict(cls, data: dict) -> "NutritionInput":
        """Build from a request body or a profiles row. Raises ValueError with a readable message."""
        sex = data.get("sex")
        if sex not in ("male", "female", "other"):
            raise ValueError("sex must be male, female or other")

        if data.get("age") is not None:
            age = int(data["age"])
        elif data.get("date_of_birth"):
            age = age_from_dob(date.fromisoformat(str(data["date_of_birth"])))
        else:
            raise ValueError("age or date_of_birth is required")
        if not 18 <= age <= 100:
            raise ValueError("these formulas are for adults aged 18-100")

        try:
            height = float(data["height_cm"])
            weight = float(data["weight_kg"])
        except (KeyError, TypeError, ValueError):
            raise ValueError("height_cm and weight_kg are required numbers") from None
        if not 100 <= height <= 250:
            raise ValueError("height_cm must be between 100 and 250")
        if not 25 <= weight <= 300:
            raise ValueError("weight_kg must be between 25 and 300")

        activity = data.get("activity_level") or "sedentary"
        if activity not in ACTIVITY_FACTORS:
            raise ValueError(f"activity_level must be one of {', '.join(ACTIVITY_FACTORS)}")
        goal = data.get("goal") or "maintain"
        if goal not in GOAL_ADJUSTMENT:
            raise ValueError("goal must be lose, maintain or gain")

        conditions = tuple(sorted({str(c).strip().lower() for c in data.get("conditions") or []}))
        return cls(sex, age, height, weight, activity, goal, conditions)


def age_from_dob(dob: date, today: date | None = None) -> int:
    today = today or date.today()
    return today.year - dob.year - ((today.month, today.day) < (dob.month, dob.day))


def bmr_mifflin_st_jeor(sex: str, weight_kg: float, height_cm: float, age: int) -> float:
    base = 10 * weight_kg + 6.25 * height_cm - 5 * age
    return base + {"male": 5, "female": -161}.get(sex, -78)  # "other": midpoint


def bmi_category_asian(bmi: float) -> str:
    if bmi < 18.5:
        return "underweight"
    if bmi < 23:
        return "normal"
    if bmi < 25:
        return "overweight"
    return "obese"


def compute_targets(person: NutritionInput) -> dict:
    conditions = set(person.conditions)
    notes: list[str] = []

    bmi = person.weight_kg / (person.height_cm / 100) ** 2
    bmr = bmr_mifflin_st_jeor(person.sex, person.weight_kg, person.height_cm, person.age)
    tdee = bmr * ACTIVITY_FACTORS[person.activity_level]

    goal = person.goal
    if "pregnancy" in conditions and goal == "lose":
        goal = "maintain"
        notes.append("Weight loss is not advised during pregnancy; plan set to maintain.")
    calories = tdee + GOAL_ADJUSTMENT[goal]
    floor = MIN_CALORIES[person.sex]
    if calories < floor:
        calories = floor
        notes.append(f"Calories kept at the safe minimum of {floor} kcal.")
    if "pregnancy" in conditions:
        calories += 350
        notes.append("Pregnancy: +350 kcal (2nd/3rd trimester guidance). Follow your obstetrician's advice.")

    # Protein (g/kg)
    protein_per_kg = 0.83
    if goal == "lose" or "diabetes" in conditions:
        protein_per_kg = 1.0
    if "pregnancy" in conditions:
        protein_per_kg = 1.1
    if "kidney_disease" in conditions:
        protein_per_kg = 0.6
        notes.append("Kidney disease: protein, potassium, phosphorus and fluid limits must be set by your nephrologist.")
    protein_g = person.weight_kg * protein_per_kg

    # Fat and carbohydrate (share of calories)
    fat_pct = 0.20 if conditions & {"high_cholesterol", "heart_disease"} else 0.25
    if "diabetes" in conditions:
        fat_pct = 0.30
    carbs_pct_max = 0.50 if "diabetes" in conditions else 0.60

    protein_kcal = protein_g * 4
    fat_kcal = calories * fat_pct
    carbs_kcal = calories - protein_kcal - fat_kcal
    if carbs_kcal > calories * carbs_pct_max:
        extra = carbs_kcal - calories * carbs_pct_max
        carbs_kcal -= extra
        if "kidney_disease" in conditions:
            fat_kcal += extra
        else:
            protein_kcal += extra

    sodium_mg = 2000
    if conditions & {"hypertension", "heart_disease", "kidney_disease"}:
        sodium_mg = 1500
    added_sugar_g = 0 if "diabetes" in conditions else 25
    if "diabetes" in conditions:
        notes.append("Diabetes: avoid added sugar; prefer low-GI whole grains, millets, dal and vegetables.")
    if "high_cholesterol" in conditions or "heart_disease" in conditions:
        notes.append("Limit saturated fat (ghee, butter, fried snacks); use small amounts of vegetable oil.")
    if "anemia" in conditions:
        notes.append("Anaemia: include iron-rich foods (green leafy vegetables, ragi, dates, legumes) with vitamin C; avoid tea with meals.")
    if "thyroid" in conditions:
        notes.append("Thyroid: take thyroid tablets on an empty stomach, 30-60 min before food.")
    unknown = conditions - KNOWN_CONDITIONS
    if unknown:
        notes.append(f"No specific rules for: {', '.join(sorted(unknown))}. Ask your doctor.")

    water_ml = None if "kidney_disease" in conditions else round(person.weight_kg * 35, -1)

    return {
        "age": person.age,
        "bmi": round(bmi, 1),
        "bmi_category": bmi_category_asian(bmi),
        "bmr_kcal": round(bmr),
        "maintenance_kcal": round(tdee),
        "goal": goal,
        "calories_kcal": round(calories),
        "protein_g": round(protein_kcal / 4),
        "carbs_g": round(carbs_kcal / 4),
        "fat_g": round(fat_kcal / 9),
        "fibre_g": round(calories / 1000 * 14),
        "sodium_mg_max": sodium_mg,
        "added_sugar_g_max": added_sugar_g,
        "water_ml": water_ml,
        "notes": notes,
        "disclaimer": "General guidance only, not a substitute for advice from your doctor or dietitian.",
    }
