"""Database access for the admin dashboard (secret key; only reached after the admin check)."""
from __future__ import annotations

from datetime import datetime, timedelta, timezone

from flask import current_app
from supabase import create_client

from ..supabase_client import admin_client

ROLES = ("user", "driver", "admin")


class SupabaseAdminStore:
    def __init__(self, db=None):
        self.db = db or admin_client()

    # --- sign-in ---------------------------------------------------------------
    def sign_in(self, email: str, password: str) -> str | None:
        """User id if the email and password are right, else None.

        A throwaway client is used so the shared admin client never holds a user session."""
        cfg = current_app.config
        client = create_client(cfg["SUPABASE_URL"], cfg["SUPABASE_SECRET_KEY"])
        try:
            res = client.auth.sign_in_with_password({"email": email, "password": password})
        except Exception:
            return None
        return res.user.id if res and res.user else None

    def get_admin(self, user_id: str) -> dict | None:
        res = (self.db.table("profiles").select("id, full_name, role")
               .eq("id", user_id).eq("role", "admin").limit(1).execute())
        return res.data[0] if res.data else None

    # --- overview --------------------------------------------------------------
    def _count(self, table: str, **filters) -> int:
        q = self.db.table(table).select("*", count="exact", head=True)
        for col, val in filters.items():
            if col.endswith("__gte"):
                q = q.gte(col[:-5], val)
            elif isinstance(val, (list, tuple)):
                q = q.in_(col, list(val))
            else:
                q = q.eq(col, val)
        return q.execute().count or 0

    def overview(self) -> dict:
        week_ago = (datetime.now(timezone.utc) - timedelta(days=7)).isoformat()
        return {
            "users": self._count("profiles"),
            "drivers": self._count("profiles", role="driver"),
            "donors_available": self._count("donors", available=True),
            "ambulances_available": self._count("ambulances", status="available", verified=True),
            "ambulances_unverified": self._count("ambulances", verified=False),
            "blood_open": self._count("blood_requests", status="open"),
            "ambulance_active": self._count("ambulance_requests",
                                            status=("requested", "accepted", "en_route", "arrived")),
            "sos_active": self._count("sos_events", status="active"),
            "sos_week": self._count("sos_events", created_at__gte=week_ago),
            "calls_week": self._count("call_logs", created_at__gte=week_ago),
        }

    # --- lists -----------------------------------------------------------------
    def users(self, search: str = "", limit: int = 100) -> list[dict]:
        q = (self.db.table("profiles")
             .select("id, full_name, phone, role, blood_group, onboarded, ai_consent, created_at")
             .order("created_at", desc=True).limit(limit))
        if search:
            safe = search.replace(",", " ").replace("(", " ").replace(")", " ").strip()
            q = q.or_(f"full_name.ilike.%{safe}%,phone.ilike.%{safe}%")
        return q.execute().data or []

    def set_role(self, user_id: str, role: str) -> None:
        if role not in ROLES:
            raise ValueError("unknown role")
        self.db.table("profiles").update({"role": role}).eq("id", user_id).execute()

    def ambulances(self) -> list[dict]:
        return (self.db.table("ambulances")
                .select("id, vehicle_number, ambulance_type, status, verified, lat, lng, location_updated_at, "
                        "created_at, driver:profiles!ambulances_driver_id_fkey(full_name, phone)")
                .order("verified").order("created_at", desc=True).execute().data or [])

    def set_verified(self, ambulance_id: str, verified: bool) -> None:
        update = {"verified": verified}
        if not verified:
            update["status"] = "offline"
        self.db.table("ambulances").update(update).eq("id", ambulance_id).execute()

    def blood_requests(self, limit: int = 50) -> list[dict]:
        return (self.db.table("blood_requests")
                .select("id, patient_name, blood_group, units, hospital_name, urgency, status, needed_by, "
                        "created_at, requester:profiles!blood_requests_requester_id_fkey(full_name, phone)")
                .order("created_at", desc=True).limit(limit).execute().data or [])

    def ambulance_requests(self, limit: int = 50) -> list[dict]:
        return (self.db.table("ambulance_requests")
                .select("id, status, pickup_address, notes, lat, lng, created_at, updated_at, "
                        "requester:profiles!ambulance_requests_requester_id_fkey(full_name, phone), "
                        "ambulance:ambulances(vehicle_number)")
                .order("created_at", desc=True).limit(limit).execute().data or [])

    def sos_events(self, limit: int = 50) -> list[dict]:
        return (self.db.table("sos_events")
                .select("id, lat, lng, message, status, created_at, resolved_at, "
                        "user:profiles!sos_events_user_id_fkey(full_name, phone)")
                .order("created_at", desc=True).limit(limit).execute().data or [])

    def call_logs(self, limit: int = 100) -> list[dict]:
        return (self.db.table("call_logs")
                .select("id, attempt, rang_at, outcome, response, speech_text, "
                        "user:profiles!call_logs_user_id_fkey(full_name), "
                        "appointment:appointments(title, scheduled_at)")
                .order("rang_at", desc=True).limit(limit).execute().data or [])

    def audit(self, limit: int = 100) -> list[dict]:
        return (self.db.table("audit_log")
                .select("id, action, entity, entity_id, details, created_at, "
                        "actor:profiles!audit_log_actor_id_fkey(full_name)")
                .order("created_at", desc=True).limit(limit).execute().data or [])

    def map_points(self) -> dict:
        ambulances = (self.db.table("ambulances")
                      .select("vehicle_number, status, lat, lng").eq("verified", True)
                      .neq("status", "offline").not_.is_("lat", "null").execute().data or [])
        requests = (self.db.table("ambulance_requests").select("status, lat, lng, pickup_address")
                    .in_("status", ["requested", "accepted", "en_route", "arrived"]).execute().data or [])
        blood = (self.db.table("blood_requests").select("blood_group, units, hospital_name, lat, lng")
                 .eq("status", "open").execute().data or [])
        sos = (self.db.table("sos_events").select("lat, lng, created_at").eq("status", "active")
               .not_.is_("lat", "null").execute().data or [])
        return {"ambulances": ambulances, "requests": requests, "blood": blood, "sos": sos}

    def log(self, actor_id: str, action: str, entity: str, entity_id: str, details: dict | None = None) -> None:
        self.db.table("audit_log").insert({"actor_id": actor_id, "action": action, "entity": entity,
                                           "entity_id": entity_id, "details": details or {}}).execute()
