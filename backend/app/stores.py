"""Database access used by the API routes, through the Supabase secret key.

The secret key bypasses row-level security, so every method here filters by the
signed-in user's id itself. Tests replace these classes with in-memory fakes
through app.config (see tests/test_reports.py).
"""
from __future__ import annotations

from .supabase_client import admin_client

REPORTS_BUCKET = "reports"


class SupabaseReportStore:
    def __init__(self, db=None):
        self.db = db or admin_client()

    def get_report(self, report_id: str, user_id: str) -> dict | None:
        res = (self.db.table("reports").select("*")
               .eq("id", report_id).eq("user_id", user_id).limit(1).execute())
        return res.data[0] if res.data else None

    def get_profile(self, user_id: str) -> dict:
        res = (self.db.table("profiles")
               .select("ai_consent, preferred_language, sex, date_of_birth, height_cm, weight_kg, "
                       "activity_level, diet_type, conditions, allergies")
               .eq("id", user_id).limit(1).execute())
        return res.data[0] if res.data else {}

    def download(self, path: str) -> bytes:
        return self.db.storage.from_(REPORTS_BUCKET).download(path)

    def save_analysis(self, report: dict, result: dict) -> None:
        report_id, user_id = report["id"], report["user_id"]
        measured_on = result["report_date"] or report.get("report_date")
        self.db.table("report_values").delete().eq("report_id", report_id).eq("user_id", user_id).execute()
        if result["values"]:
            rows = [{**v, "report_id": report_id, "user_id": user_id, "measured_on": measured_on}
                    for v in result["values"]]
            self.db.table("report_values").insert(rows).execute()
        update = {"ai_summary": result["summary"], "ai_status": "done"}
        if not report.get("report_date") and result["report_date"]:
            update["report_date"] = result["report_date"]
        self.db.table("reports").update(update).eq("id", report_id).eq("user_id", user_id).execute()

    def mark_failed(self, report: dict) -> None:
        (self.db.table("reports").update({"ai_status": "failed"})
         .eq("id", report["id"]).eq("user_id", report["user_id"]).execute())


class SupabaseNutritionStore:
    """Reads what the meal planner needs and caches plans in meal_plans."""

    def __init__(self, db=None):
        self.db = db or admin_client()

    def get_profile(self, user_id: str) -> dict:
        return SupabaseReportStore(self.db).get_profile(user_id)

    def medicine_names(self, user_id: str) -> list[str]:
        res = (self.db.table("medicines").select("name, composition")
               .eq("user_id", user_id).eq("active", True).execute())
        return [" ".join(filter(None, (m.get("name"), m.get("composition")))) for m in res.data or []]

    def abnormal_values(self, user_id: str, limit: int = 10) -> list[dict]:
        res = (self.db.table("report_values")
               .select("test_name, value, value_text, unit, flag, measured_on")
               .eq("user_id", user_id).in_("flag", ["low", "high"])
               .order("measured_on", desc=True).limit(limit).execute())
        return [{"test": v["test_name"], "result": v["value"] if v["value"] is not None else v["value_text"],
                 "unit": v.get("unit"), "flag": v["flag"]} for v in res.data or []]

    def latest_plan(self, user_id: str) -> dict | None:
        res = (self.db.table("meal_plans").select("*").eq("user_id", user_id)
               .order("created_at", desc=True).limit(1).execute())
        return res.data[0] if res.data else None

    def save_plan(self, user_id: str, targets: dict, plan: dict, source: str, valid_until: str) -> dict:
        row = {"user_id": user_id, "targets": targets, "plan": plan, "source": source,
               "valid_until": valid_until}
        res = self.db.table("meal_plans").insert(row).execute()
        # Keep only the latest few plans per user.
        old = (self.db.table("meal_plans").select("id").eq("user_id", user_id)
               .order("created_at", desc=True).range(3, 50).execute())
        if old.data:
            self.db.table("meal_plans").delete().in_("id", [o["id"] for o in old.data]).execute()
        return res.data[0] if res.data else row


class SupabaseCatalog:
    """The shared medicine catalogue (not per-user data)."""

    def __init__(self, db=None):
        self.db = db or admin_client()

    def match(self, candidates: list[str], limit: int = 5) -> list[dict]:
        if not candidates:
            return []
        res = self.db.rpc("match_medicines", {"candidates": candidates[:10], "p_limit": limit}).execute()
        return res.data or []


class SupabaseTaskStore:
    """Data for scheduled server tasks (cron)."""

    def __init__(self, db=None):
        self.db = db or admin_client()

    def upcoming_call_appointments(self, start_iso: str, end_iso: str) -> list[dict]:
        """Open appointments with calls on, whose patient has a caretaker, with both profiles."""
        rows = (self.db.table("appointments")
                .select("id, user_id, title, doctor_name, hospital, scheduled_at, status, call_reminder, "
                        "patient:profiles!appointments_user_id_fkey(full_name, caretaker_id)")
                .eq("call_reminder", True).in_("status", ["scheduled", "callback_requested"])
                .gt("scheduled_at", start_iso).lte("scheduled_at", end_iso).execute().data or [])
        return [r for r in rows if (r.get("patient") or {}).get("caretaker_id")]

    def call_logs_for(self, appointment_ids: list[str]) -> list[dict]:
        if not appointment_ids:
            return []
        return (self.db.table("call_logs").select("appointment_id, called_user_id, outcome, response")
                .in_("appointment_id", appointment_ids).execute().data or [])

    def fcm_token(self, user_id: str) -> str | None:
        res = self.db.table("profiles").select("fcm_token").eq("id", user_id).limit(1).execute()
        return res.data[0]["fcm_token"] if res.data else None

    def add_call_log(self, row: dict) -> str:
        return self.db.table("call_logs").insert(row).execute().data[0]["id"]
