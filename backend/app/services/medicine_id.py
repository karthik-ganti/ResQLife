"""Reading a medicine strip or box with the AI vision model (fallback when on-device OCR is weak)."""
from __future__ import annotations

import re

ID_SYSTEM = """You read photos of Indian medicine packaging (strips, blister packs, boxes, bottles).
Reply with JSON only:
{"is_medicine_pack": true, "brand_name": "Dolo 650", "strength": "650 mg",
 "composition": "Paracetamol 650 mg", "form": "tablet", "manufacturer": "Micro Labs",
 "expiry": "2027-08", "batch": "DOBS3975", "confidence": "high"}
Rules:
- Copy only what is printed and readable. Use null for anything you cannot read; never guess.
- form is one of tablet, capsule, syrup, injection, drops, inhaler, other.
- expiry as YYYY-MM when printed (EXP 08/2027 -> 2027-08).
- confidence: high (name clearly printed), medium (partly visible), low (unsure).
- If the photo is not medicine packaging (for example loose tablets or something else), set
  is_medicine_pack to false and the other fields to null."""

ID_PROMPT = "Read the medicine packaging in this photo."

FORMS = {"tablet", "capsule", "syrup", "injection", "drops", "inhaler", "other"}
_EXPIRY = re.compile(r"^(20\d\d)-(0[1-9]|1[0-2])$")


def _text(v, limit: int = 120) -> str | None:
    if isinstance(v, (int, float)) and not isinstance(v, bool):
        v = str(v)
    if not isinstance(v, str):
        return None
    v = " ".join(v.split())
    return v[:limit] if v and v.lower() not in ("null", "none", "unknown", "n/a") else None


def clean_read(raw) -> dict:
    """Keep only well-formed fields from the AI reply. Raises ValueError if it is not an object."""
    if not isinstance(raw, dict):
        raise ValueError("reply is not an object")
    form = _text(raw.get("form"), 20)
    expiry = _text(raw.get("expiry"), 7)
    confidence = _text(raw.get("confidence"), 10)
    return {
        "is_medicine_pack": raw.get("is_medicine_pack") is not False,
        "brand_name": _text(raw.get("brand_name"), 80),
        "strength": _text(raw.get("strength"), 40),
        "composition": _text(raw.get("composition"), 200),
        "form": form.lower() if form and form.lower() in FORMS else None,
        "manufacturer": _text(raw.get("manufacturer"), 80),
        "expiry": expiry if expiry and _EXPIRY.match(expiry) else None,
        "batch": _text(raw.get("batch"), 30),
        "confidence": confidence.lower() if confidence and confidence.lower() in ("high", "medium", "low") else "low",
    }


def candidates_from_read(read: dict) -> list[str]:
    """Search strings for the catalogue, most specific first."""
    brand, strength = read.get("brand_name"), read.get("strength")
    out = []
    if brand and strength:
        digits = re.sub(r"[^\d.]", "", strength)
        out.append(brand if digits and digits in brand else f"{brand} {digits or strength}")
    for v in (brand, read.get("composition")):
        if v and v not in out:
            out.append(v)
    return out
