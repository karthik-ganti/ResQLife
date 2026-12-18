"""When to call the caretaker about a patient's appointment.

The patient's own phone rings the day before (on-device call). If the patient has not
confirmed and either declined, asked for later twice, or the call never happened (phone off,
app removed), the server calls the caretaker once.
"""
from __future__ import annotations

from datetime import datetime, timedelta

WINDOW = timedelta(hours=26)      # look at appointments in the next 26 hours
NO_CALL_GRACE = timedelta(hours=20)  # by 20 h before, the day-before call should have happened


def needs_caretaker_call(appointment: dict, logs: list[dict], now: datetime) -> str | None:
    """Reason to call the caretaker, or None. `logs` are this appointment's call_logs rows."""
    at = appointment["scheduled_at"]
    if not appointment.get("call_reminder", True) or appointment.get("status") not in ("scheduled", "callback_requested"):
        return None
    if not (now < at <= now + WINDOW):
        return None
    patient = appointment["user_id"]
    if any(l["called_user_id"] != patient for l in logs):
        return None  # caretaker already called
    own = [l for l in logs if l["called_user_id"] == patient]
    if any(l.get("response") == "confirm" for l in own):
        return None
    declined = sum(1 for l in own if l.get("outcome") in ("declined", "missed"))
    later = sum(1 for l in own if l.get("response") == "callback")
    if declined >= 2:
        return "declined"
    if later >= 2:
        return "postponed"
    if not own and at - now <= NO_CALL_GRACE:
        return "no_answer"
    return None


def caretaker_script(patient_name: str, appointment: dict, reason: str, when_text: str) -> str:
    why = {"declined": "did not take the reminder call",
           "postponed": "asked to be reminded later twice",
           "no_answer": "could not be reached"}[reason]
    where = ", ".join(filter(None, (appointment.get("doctor_name"), appointment.get("hospital"))))
    return (f"Hello. This is ResQLife calling about {patient_name or 'your family member'}, who {why}. "
            f"They have {appointment['title']} {when_text}{' with ' + where if where else ''}. "
            "Please make sure they go. Say yes if you will help.")
