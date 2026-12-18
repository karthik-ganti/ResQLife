from datetime import date

import pytest

from app.services.nutrition import (
    NutritionInput, age_from_dob, bmi_category_asian, bmr_mifflin_st_jeor, compute_targets,
)


def person(**overrides):
    data = {"sex": "male", "age": 25, "height_cm": 175, "weight_kg": 70,
            "activity_level": "sedentary", "goal": "maintain", "conditions": []}
    data.update(overrides)
    return NutritionInput.from_dict(data)


def test_bmr_matches_mifflin_st_jeor():
    # 10*70 + 6.25*175 - 5*25 + 5 = 1673.75
    assert bmr_mifflin_st_jeor("male", 70, 175, 25) == pytest.approx(1673.75)
    # female: 10*60 + 6.25*160 - 5*30 - 161 = 1289
    assert bmr_mifflin_st_jeor("female", 60, 160, 30) == pytest.approx(1289)


def test_maintenance_calories_use_activity_factor():
    t = compute_targets(person())
    assert t["bmr_kcal"] == 1674
    assert t["maintenance_kcal"] == round(1673.75 * 1.2)
    assert t["calories_kcal"] == t["maintenance_kcal"]


def test_macros_add_up_to_calories():
    for conditions in ([], ["diabetes"], ["kidney_disease"], ["heart_disease", "hypertension"]):
        t = compute_targets(person(conditions=conditions, activity_level="moderate"))
        kcal = t["protein_g"] * 4 + t["carbs_g"] * 4 + t["fat_g"] * 9
        assert kcal == pytest.approx(t["calories_kcal"], abs=15), conditions


def test_weight_loss_never_goes_below_safe_minimum():
    t = compute_targets(person(sex="female", age=60, height_cm=150, weight_kg=45, goal="lose"))
    assert t["calories_kcal"] == 1200
    assert any("safe minimum" in n for n in t["notes"])


def test_diabetes_caps_carbs_and_sugar():
    t = compute_targets(person(conditions=["Diabetes"]))
    assert t["carbs_g"] * 4 <= t["calories_kcal"] * 0.50 + 4
    assert t["added_sugar_g_max"] == 0


def test_hypertension_lowers_sodium():
    assert compute_targets(person())["sodium_mg_max"] == 2000
    assert compute_targets(person(conditions=["hypertension"]))["sodium_mg_max"] == 1500


def test_kidney_disease_limits_protein_and_leaves_water_to_doctor():
    t = compute_targets(person(conditions=["kidney_disease"]))
    assert t["protein_g"] == round(70 * 0.6)
    assert t["water_ml"] is None


def test_pregnancy_overrides_weight_loss():
    t = compute_targets(person(sex="female", goal="lose", conditions=["pregnancy"]))
    assert t["goal"] == "maintain"


def test_asian_bmi_cutoffs():
    assert bmi_category_asian(22.9) == "normal"
    assert bmi_category_asian(23.0) == "overweight"
    assert bmi_category_asian(25.0) == "obese"


def test_age_from_date_of_birth():
    assert age_from_dob(date(2000, 6, 15), today=date(2026, 6, 14)) == 25
    assert age_from_dob(date(2000, 6, 15), today=date(2026, 6, 15)) == 26
    assert person(age=None, date_of_birth="1990-01-01").age >= 36


@pytest.mark.parametrize("bad, message", [
    ({"sex": "x"}, "sex"),
    ({"age": 15}, "adults"),
    ({"height_cm": "abc"}, "height_cm"),
    ({"activity_level": "couch"}, "activity_level"),
    ({"goal": "bulk"}, "goal"),
])
def test_invalid_input_is_rejected(bad, message):
    with pytest.raises(ValueError, match=message):
        person(**bad)
