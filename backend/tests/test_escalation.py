from datetime import datetime, timedelta, timezone

import pytest

from app import create_app
from app.services.escalation import caretaker_script, needs_caretaker_call

NOW = datetime(2026, 12, 18, 12, 0, tzinfo=timezone.utc)
PATIENT, CARETAKER = "p1", "c1"


def appt(hours_ahead=18, **kw):
    return {"id": "a1", "user_id": PATIENT, "title": "Eye checkup", "doctor_name": "Dr. Rao", "hospital": None,
            "scheduled_at": NOW + timedelta(hours=hours_ahead), "status": "scheduled", "call_reminder": True, **kw}


def log(outcome=None, response=None, to=PATIENT):
    return {"appointment_id": "a1", "called_user_id": to, "outcome": outcome, "response": response}


@pytest.mark.parametrize("logs, hours, expected", [
    ([], 18, "no_answer"),                                     # day-before call never happened
    ([], 23, None),                                            # still time for the day-before call
    ([log("declined"), log("declined")], 10, "declined"),
    ([log("declined")], 10, None),
    ([log("answered", "callback"), log("answered", "callback")], 5, "postponed"),
    ([log("answered", "callback"), log("answered", "confirm")], 5, None),
    ([log("declined"), log("declined"), log(to=CARETAKER)], 5, None),  # caretaker already called
    ([], 30, None),                                            # outside the window
    ([], -1, None),                                            # already past
])
def test_needs_caretaker_call(logs, hours, expected):
    assert needs_caretaker_call(appt(hours), logs, NOW) == expected


def test_no_escalation_when_calls_off_or_confirmed():
    assert needs_caretaker_call(appt(call_reminder=False), [], NOW) is None
    assert needs_caretaker_call(appt(status="confirmed"), [], NOW) is None


def test_caretaker_script():
    s = caretaker_script("Lakshmi", appt(), "declined", "tomorrow at 10:30 am")
    assert "Lakshmi, who did not take the reminder call" in s and "with Dr. Rao" in s


class FakeTaskStore:
    def __init__(self):
        self.added = []

    def upcoming_call_appointments(self, start, end):
        at = datetime.now(timezone.utc) + timedelta(hours=18)
        return [{**appt(), "scheduled_at": at.isoformat(),
                 "patient": {"full_name": "Lakshmi", "caretaker_id": CARETAKER}}]

    def call_logs_for(self, ids):
        return []

    def fcm_token(self, uid):
        return None

    def add_call_log(self, row):
        self.added.append(row)
        return "call-1"


def client_for(store, secret="s3cret"):
    return create_app({"TESTING": True, "CRON_SECRET": secret, "TASK_STORE": store}).test_client()


def test_escalate_route_needs_secret():
    assert client_for(FakeTaskStore()).post("/tasks/escalate-calls").status_code == 403
    assert client_for(FakeTaskStore(), secret="").post("/tasks/escalate-calls",
                                                       headers={"X-Cron-Secret": ""}).status_code == 503


def test_escalate_route_logs_caretaker_call():
    store = FakeTaskStore()
    res = client_for(store).post("/tasks/escalate-calls", headers={"X-Cron-Secret": "s3cret"})
    assert res.status_code == 200
    body = res.get_json()
    assert body == {"checked": 1, "called": [{"appointment_id": "a1", "reason": "no_answer", "pushed": False}]}
    row = store.added[0]
    assert row["called_user_id"] == CARETAKER and row["user_id"] == PATIENT
    assert "Lakshmi, who could not be reached" in row["script"]
    assert "tomorrow at" in row["script"] or "today at" in row["script"]
