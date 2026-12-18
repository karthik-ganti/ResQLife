"""Reading medical reports with AI, and cleaning what the AI returns.

The AI's reply is treated as untrusted input: every field is type-checked, lengths are
capped, and high/low flags are recomputed from the numbers instead of trusting the model.
"""
from __future__ import annotations

import re
from datetime import date

LANGUAGE_NAMES = {"en": "English", "te": "Telugu", "hi": "Hindi"}

SYSTEM_PROMPT = """You read Indian medical documents (lab reports, prescriptions, scans, discharge summaries)
for a patient health app. Reply with JSON only, matching this shape:
{
  "summary": "plain-language summary for the patient",
  "report_date": "YYYY-MM-DD or null",
  "values": [{"test_name": "...", "value": 5.6, "value_text": null, "unit": "...",
              "ref_low": 4.0, "ref_high": 5.6}],
  "medicines": [{"name": "...", "dosage": "...", "times_per_day": 2, "duration_days": 5,
                 "instructions": "after food"}]
}
Rules:
- Copy numbers exactly as printed. Use null for anything you cannot read. Never guess.
- "value" is a number; put non-numeric results (e.g. "Positive", "Reactive") in "value_text".
- "values" lists test results only; "medicines" lists prescribed medicines only (empty for lab reports).
- For prescriptions, convert schedules like 1-0-1 to times_per_day (1-0-1 = 2, 1-1-1 = 3).
- The summary: at most 120 words, simple words, say which results are outside the normal range,
  do not diagnose, do not recommend changing medicines, and end by advising the patient to discuss
  the report with their doctor.
- If the document is not a medical document, return an empty "values" and "medicines" and say so
  in the summary."""


def build_prompt(report_type: str, language: str = "en") -> str:
    lang = LANGUAGE_NAMES.get(language, "English")
    return (
        f"This document was uploaded as a {report_type.replace('_', ' ')}. "
        f"Extract it as JSON. Write the summary in {lang}; keep test and medicine names in English."
    )


_NUMBER = re.compile(r"-?\d+(?:\.\d+)?")


def to_number(value) -> float | None:
    """Accepts 5.6, "5.6", "5,600", "< 5.6"; returns None for anything else."""
    if isinstance(value, bool) or value is None:
        return None
    if isinstance(value, (int, float)):
        return float(value)
    if isinstance(value, str):
        match = _NUMBER.search(value.replace(",", ""))
        return float(match.group()) if match else None
    return None


def _text(value, limit: int) -> str | None:
    if not isinstance(value, str):
        return None
    value = " ".join(value.split())
    return value[:limit] if value else None


def flag_for(value: float | None, low: float | None, high: float | None) -> str | None:
    if value is None or (low is None and high is None):
        return None
    if low is not None and value < low:
        return "low"
    if high is not None and value > high:
        return "high"
    return "normal"


def _date(value) -> str | None:
    try:
        d = date.fromisoformat(str(value))
    except (TypeError, ValueError):
        return None
    if d > date.today() or d.year < 1950:
        return None
    return d.isoformat()


def clean_extraction(raw, report_type: str) -> dict:
    """Validated {"summary", "report_date", "values", "medicines"} from the AI's JSON."""
    if not isinstance(raw, dict):
        raise ValueError("AI reply was not a JSON object")

    values = []
    for item in raw.get("values") or []:
        if not isinstance(item, dict):
            continue
        name = _text(item.get("test_name"), 100)
        if not name:
            continue
        value = to_number(item.get("value"))
        value_text = None if value is not None else _text(item.get("value_text") or item.get("value"), 60)
        low, high = to_number(item.get("ref_low")), to_number(item.get("ref_high"))
        if low is not None and high is not None and low > high:
            low, high = high, low
        values.append({
            "test_name": name,
            "value": value,
            "value_text": value_text,
            "unit": _text(item.get("unit"), 30),
            "ref_low": low,
            "ref_high": high,
            "flag": flag_for(value, low, high),
        })
        if len(values) >= 80:
            break

    medicines = []
    if report_type == "prescription":
        for item in raw.get("medicines") or []:
            if not isinstance(item, dict):
                continue
            name = _text(item.get("name"), 100)
            if not name:
                continue
            per_day = to_number(item.get("times_per_day"))
            days = to_number(item.get("duration_days"))
            medicines.append({
                "name": name,
                "dosage": _text(item.get("dosage"), 60),
                "times_per_day": int(per_day) if per_day and 1 <= per_day <= 6 else None,
                "duration_days": int(days) if days and 1 <= days <= 365 else None,
                "instructions": _text(item.get("instructions"), 100),
            })
            if len(medicines) >= 30:
                break

    summary = raw.get("summary")
    summary = summary.strip()[:2000] if isinstance(summary, str) else ""
    return {
        "summary": summary or "The AI could not summarise this document.",
        "report_date": _date(raw.get("report_date")),
        "values": values,
        "medicines": medicines,
    }
