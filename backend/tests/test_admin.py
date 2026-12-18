import re

import pytest

from app import create_app
from app.admin import fmt_time

ADMIN_ID, USER_ID = "admin-1", "user-2"


class FakeAdminStore:
    def __init__(self):
        self.roles = {ADMIN_ID: "admin", USER_ID: "user"}
        self.passwords = {"admin@x.in": ("pw", ADMIN_ID), "user@x.in": ("pw", USER_ID)}
        self.verified = {}
        self.logged = []

    def sign_in(self, email, password):
        pw, uid = self.passwords.get(email, (None, None))
        return uid if pw == password else None

    def get_admin(self, uid):
        return {"id": uid, "full_name": "Asha Admin", "role": "admin"} if self.roles.get(uid) == "admin" else None

    def overview(self):
        return {k: 0 for k in ("users", "drivers", "donors_available", "ambulances_available",
                               "ambulances_unverified", "blood_open", "ambulance_active", "sos_active",
                               "sos_week", "calls_week")} | {"sos_active": 2}

    def users(self, search="", limit=100):
        return [{"id": uid, "full_name": "<b>Ravi</b>" if uid == USER_ID else "Asha", "phone": "98480",
                 "role": role, "blood_group": "O+", "onboarded": True, "ai_consent": False,
                 "created_at": "2026-12-18T09:35:00+00:00"} for uid, role in self.roles.items()]

    def set_role(self, uid, role):
        self.roles[uid] = role

    def ambulances(self):
        return [{"id": "amb-1", "vehicle_number": "AP05 TA 1234", "ambulance_type": "basic", "status": "offline",
                 "verified": False, "lat": None, "lng": None, "location_updated_at": None,
                 "created_at": "2026-12-18T09:35:00+00:00", "driver": {"full_name": "Driver", "phone": "9"}}]

    def set_verified(self, aid, verified):
        self.verified[aid] = verified

    def blood_requests(self, limit=50):
        return [{"id": "b1", "patient_name": "P", "blood_group": "B+", "units": 2, "hospital_name": "GGH",
                 "urgency": "urgent", "status": "open", "needed_by": None, "created_at": "2026-12-18T10:00:00Z",
                 "requester": {"full_name": "R", "phone": "1"}}]

    def ambulance_requests(self, limit=50):
        return [{"id": "r1", "status": "en_route", "pickup_address": None, "notes": None, "lat": 16.9, "lng": 82.2,
                 "created_at": "2026-12-18T10:00:00Z", "updated_at": "2026-12-18T10:05:00Z",
                 "requester": {"full_name": "R", "phone": "1"}, "ambulance": {"vehicle_number": "AP05"}}]

    def sos_events(self, limit=50):
        return [{"id": "s1", "lat": 16.9, "lng": 82.2, "message": None, "status": "active",
                 "created_at": "2026-12-18T10:00:00Z", "resolved_at": None, "user": None}]

    def call_logs(self, limit=100):
        return [{"id": "c1", "attempt": 1, "rang_at": "2026-12-18T10:00:00Z", "outcome": "answered",
                 "response": "confirm", "speech_text": "yes", "user": {"full_name": "R"},
                 "appointment": {"title": "Eye checkup", "scheduled_at": "2026-12-19T04:30:00Z"}}]

    def audit(self, limit=100):
        return [{"id": 1, "action": "set_role", "entity": "profiles", "entity_id": USER_ID,
                 "details": {"role": "driver"}, "created_at": "2026-12-18T10:00:00Z", "actor": {"full_name": "A"}}]

    def map_points(self):
        return {"ambulances": [{"vehicle_number": "</script><script>alert(1)</script>", "status": "available",
                                "lat": 16.9, "lng": 82.2}], "requests": [], "blood": [], "sos": []}

    def log(self, actor, action, entity, entity_id, details=None):
        self.logged.append((actor, action, entity_id))


@pytest.fixture
def setup():
    store = FakeAdminStore()
    app = create_app({"TESTING": True, "SECRET_KEY": "test", "ADMIN_STORE": store})
    return app.test_client(), store


def csrf_of(client, path="/admin/login"):
    html = client.get(path).get_data(as_text=True)
    return re.search(r'name="csrf" value="([^"]+)"', html).group(1)


def sign_in(client, email="admin@x.in", password="pw"):
    token = csrf_of(client)
    return client.post("/admin/login", data={"email": email, "password": password, "csrf": token})


def test_pages_need_admin_sign_in(setup):
    client, _ = setup
    res = client.get("/admin/users")
    assert res.status_code == 302 and "/admin/login" in res.location


def test_non_admin_cannot_sign_in(setup):
    client, _ = setup
    assert "not an admin" in sign_in(client, "user@x.in").get_data(as_text=True)
    assert "Wrong email" in sign_in(client, "admin@x.in", "bad").get_data(as_text=True)
    assert client.get("/admin/").status_code == 302


def test_admin_sees_every_page(setup):
    client, _ = setup
    assert sign_in(client).status_code == 302
    for path in ("/admin/", "/admin/users", "/admin/ambulances", "/admin/requests", "/admin/sos",
                 "/admin/calls", "/admin/map", "/admin/audit"):
        res = client.get(path)
        assert res.status_code == 200, path
    users = client.get("/admin/users").get_data(as_text=True)
    assert "&lt;b&gt;Ravi&lt;/b&gt;" in users  # names are escaped
    assert "18 Dec 2026, 3:05 pm" in users  # shown in IST
    page = client.get("/admin/map").get_data(as_text=True)
    assert "</script><script>alert" not in page  # map data cannot break out of the script tag


def test_forms_need_csrf_token(setup):
    client, store = setup
    sign_in(client)
    assert client.post(f"/admin/users/{USER_ID}/role", data={"role": "driver"}).status_code == 400
    assert store.roles[USER_ID] == "user"


def test_change_role_is_audited(setup):
    client, store = setup
    sign_in(client)
    token = csrf_of(client, "/admin/users")
    res = client.post(f"/admin/users/{USER_ID}/role", data={"role": "driver", "csrf": token})
    assert res.status_code == 302 and store.roles[USER_ID] == "driver"
    assert store.logged == [(ADMIN_ID, "set_role", USER_ID)]
    assert client.post(f"/admin/users/{USER_ID}/role", data={"role": "god", "csrf": token}).status_code == 400


def test_admin_cannot_demote_self(setup):
    client, store = setup
    sign_in(client)
    token = csrf_of(client, "/admin/users")
    client.post(f"/admin/users/{ADMIN_ID}/role", data={"role": "user", "csrf": token})
    assert store.roles[ADMIN_ID] == "admin"


def test_verify_ambulance(setup):
    client, store = setup
    sign_in(client)
    token = csrf_of(client, "/admin/ambulances")
    client.post("/admin/ambulances/amb-1/verify", data={"verified": "1", "csrf": token})
    assert store.verified == {"amb-1": True}
    assert store.logged[-1][1] == "verify_ambulance"


def test_losing_admin_role_ends_access(setup):
    client, store = setup
    sign_in(client)
    store.roles[ADMIN_ID] = "user"
    assert client.get("/admin/").status_code == 302


def test_logout(setup):
    client, _ = setup
    sign_in(client)
    token = csrf_of(client, "/admin/")
    client.post("/admin/logout", data={"csrf": token})
    assert client.get("/admin/").status_code == 302


def test_fmt_time():
    assert fmt_time("2026-12-18T18:30:00Z") == "19 Dec 2026, 12:00 am"
    assert fmt_time("2026-12-18") == "18 Dec 2026"
    assert fmt_time("garbage") == "garbage"
