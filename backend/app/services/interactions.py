"""Common food-medicine interactions, matched by medicine name or composition.

A short, curated list for patient awareness, not a complete drug database. Each entry
lists name fragments (brand or generic, lower case) and the advice to show.
"""
from __future__ import annotations

INTERACTIONS = [
    (("warfarin", "acitrom", "acenocoumarol"),
     "Blood thinner: keep green leafy vegetables (vitamin K) steady day to day; avoid sudden large changes."),
    (("metformin", "glycomet"),
     "Metformin: avoid alcohol; take with meals to reduce stomach upset."),
    (("glimepiride", "gliclazide", "glibenclamide", "insulin", "amaryl"),
     "Diabetes medicine: do not skip meals after taking it; low sugar (hypoglycaemia) can occur."),
    (("levothyroxine", "thyroxine", "thyronorm", "eltroxin"),
     "Thyroid tablet: take on an empty stomach 30-60 min before breakfast; keep milk, calcium, iron, soy "
     "and coffee 4 hours away."),
    (("atorvastatin", "simvastatin", "rosuvastatin", "amlodipine", "felodipine"),
     "Avoid grapefruit and grapefruit juice with this medicine."),
    (("ciprofloxacin", "levofloxacin", "doxycycline", "tetracycline", "ofloxacin"),
     "Antibiotic: keep milk, curd, calcium and iron supplements 2 hours away from the dose."),
    (("ferrous", "iron", "livogen", "orofer"),
     "Iron tablet: avoid tea, coffee and milk within an hour; vitamin C (lemon, amla) helps absorption."),
    (("ramipril", "enalapril", "lisinopril", "telmisartan", "losartan", "spironolactone"),
     "BP medicine: avoid salt substitutes (they contain potassium) and very high-potassium foods unless "
     "your doctor allows."),
    (("aspirin", "ecosprin", "clopidogrel", "ibuprofen", "diclofenac"),
     "Take after food; avoid alcohol (stomach bleeding risk)."),
    (("metronidazole", "tinidazole", "flagyl"),
     "Avoid all alcohol during and for 3 days after this course."),
]


def interactions_for(medicines: list[str]) -> list[dict]:
    """[{"medicine": name, "advice": text}] for each medicine with a known interaction."""
    found = []
    for med in medicines:
        lowered = med.lower()
        for fragments, advice in INTERACTIONS:
            if any(f in lowered for f in fragments):
                found.append({"medicine": med, "advice": advice})
    return found
