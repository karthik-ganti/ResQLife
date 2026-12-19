import base64
import binascii
import json
import logging
import secrets
from datetime import date, datetime, timedelta, timezone

from flask import Blueprint, current_app, g, jsonify, request

from .auth import require_user
from .llm import LLMUnavailable, ask_llm
from .services.interactions import interactions_for
from .services.medicine_id import ID_PROMPT, ID_SYSTEM, candidates_from_read, clean_read
from .services.allergies import checked_labels
from .services.meal_plans import PLAN_SYSTEM, apply_allergy_check, build_plan_prompt, clean_plan, rule_based_plan
from .services.nutrition import NutritionInput, compute_targets
from .services.reports import SYSTEM_PROMPT, build_prompt, clean_extraction
from .push import send_push
from .services.escalation import WINDOW, caretaker_script, needs_caretaker_call
from .stores import SupabaseCatalog, SupabaseNutritionStore, SupabaseReportStore, SupabaseTaskStore

log = logging.getLogger(__name__)
api = Blueprint("api", __name__)


def report_store():
    return current_app.config.get("REPORT_STORE") or SupabaseReportStore()


def nutrition_store():
    return current_app.config.get("NUTRITION_STORE") or SupabaseNutritionStore()


def task_store():
    return current_app.config.get("TASK_STORE") or SupabaseTaskStore()


def catalog():
    return current_app.config.get("CATALOG") or SupabaseCatalog()


@api.get("/health")
def health():
    return jsonify(status="ok", service="resqlife-backend")


@api.post("/api/nutrition/targets")
@require_user
def nutrition_targets():
    """Daily calorie and nutrient targets from the profile fields in the request body."""
    try:
        person = NutritionInput.from_dict(request.get_json(silent=True) or {})
    except ValueError as exc:
        return jsonify(error=str(exc)), 400
    return jsonify(compute_targets(person))


@api.post("/api/reports/<report_id>/analyze")
@require_user
def analyze_report(report_id):
    """AI reads one of the user's uploaded reports: summary, test values, prescribed medicines."""
    store = report_store()
    report = store.get_report(report_id, g.user["id"])
    if report is None:
        return jsonify(error="Report not found"), 404
    profile = store.get_profile(g.user["id"])
    if not profile.get("ai_consent"):
        return jsonify(error="Turn on AI features in your profile first."), 403

    mime = report.get("mime_type") or "application/octet-stream"
    if not (mime.startswith("image/") or mime == "application/pdf"):
        return jsonify(error="Only photos and PDFs can be read."), 400
    try:
        file_bytes = store.download(report["file_path"])
    except Exception:
        log.exception("Could not download report %s", report_id)
        return jsonify(error="Could not open the stored file."), 502

    try:
        reply = ask_llm(
            build_prompt(report.get("report_type") or "other", profile.get("preferred_language") or "en"),
            system=SYSTEM_PROMPT,
            json_output=True,
            file_bytes=file_bytes,
            file_mime=mime,
            temperature=0.1,
        )
        result = clean_extraction(reply.json(), report.get("report_type") or "other")
    except LLMUnavailable:
        store.mark_failed(report)
        return jsonify(error="The AI service is busy right now. Please try again in a minute."), 503
    except (ValueError, json.JSONDecodeError):
        store.mark_failed(report)
        return jsonify(error="The AI could not read this document. Try a clearer photo."), 422

    store.save_analysis(report, result)
    return jsonify(provider=reply.provider, **result)


PLAN_TARGET_KEYS = ("calories_kcal", "protein_g", "sodium_mg_max", "added_sugar_g_max")


@api.post("/api/nutrition/plan")
@require_user
def nutrition_plan():
    """Targets + a 7-day meal plan from the user's saved profile, medicines and report results.

    Body (optional): {"goal": "lose|maintain|gain", "refresh": false}. A plan is reused for a
    week unless the targets change or refresh is true. Without AI consent, or when the AI is
    down or returns something unusable, the built-in plan is used instead.
    """
    body = request.get_json(silent=True) or {}
    store = nutrition_store()
    uid = g.user["id"]
    profile = store.get_profile(uid)
    try:
        person = NutritionInput.from_dict({**profile, "goal": body.get("goal")})
    except ValueError as exc:
        return jsonify(error=f"Complete your profile first ({exc})."), 400
    targets = compute_targets(person)
    cautions = interactions_for(store.medicine_names(uid))
    today = date.today()

    cached = store.latest_plan(uid)
    if (cached and not body.get("refresh")
            and date.fromisoformat(str(cached["valid_until"])) >= today
            and all(cached["targets"].get(k) == targets[k] for k in PLAN_TARGET_KEYS)
            and (cached["plan"] or {}).get("allergies_checked", []) == checked_labels(profile.get("allergies"))):
        return jsonify(targets=targets, plan=cached["plan"], source=cached["source"],
                       cautions=cautions, valid_until=str(cached["valid_until"]))

    plan, source, provider = None, "rules", None
    if profile.get("ai_consent"):
        try:
            reply = ask_llm(
                build_plan_prompt(targets, profile, store.abnormal_values(uid), cautions,
                                  profile.get("preferred_language") or "en"),
                system=PLAN_SYSTEM, json_output=True, temperature=0.6,
            )
            plan, replaced = apply_allergy_check(clean_plan(reply.json(), targets["calories_kcal"], today),
                                                 targets, profile, today)
            source, provider = ("rules", None) if replaced > 3 else ("ai", reply.provider)
            if replaced:
                log.info("Meal plan: %d day(s) replaced for allergies", replaced)
        except LLMUnavailable:
            log.warning("AI unavailable for meal plan; using built-in plan")
        except (ValueError, json.JSONDecodeError) as exc:
            log.warning("Unusable AI meal plan (%s); using built-in plan", exc)
    if plan is None:
        plan = rule_based_plan(targets, profile.get("diet_type"), profile.get("conditions") or [], today,
                               profile.get("allergies") or [])

    valid_until = (today + timedelta(days=6)).isoformat()
    store.save_plan(uid, targets, plan, source, valid_until)
    return jsonify(targets=targets, plan=plan, source=source, provider=provider,
                   cautions=cautions, valid_until=valid_until)


@api.post("/api/medicines/identify")
@require_user
def identify_medicine():
    """AI reads a photo of a strip or box, then the name is matched in the medicine catalogue.

    Body: {"image": "<base64>", "mime": "image/jpeg"}. The phone tries on-device OCR first;
    this is the fallback, so it needs the user's AI consent.
    """
    body = request.get_json(silent=True) or {}
    profile = report_store().get_profile(g.user["id"])
    if not profile.get("ai_consent"):
        return jsonify(error="Turn on AI features in your profile first."), 403
    mime = body.get("mime") or "image/jpeg"
    if mime not in ("image/jpeg", "image/png", "image/webp"):
        return jsonify(error="Send a JPEG, PNG or WebP photo."), 400
    try:
        image = base64.b64decode(body.get("image") or "", validate=True)
    except (binascii.Error, ValueError):
        image = b""
    if len(image) < 1000:
        return jsonify(error="No photo received."), 400

    try:
        reply = ask_llm(ID_PROMPT, system=ID_SYSTEM, json_output=True, file_bytes=image,
                        file_mime=mime, temperature=0.0)
        read = clean_read(reply.json())
    except LLMUnavailable:
        return jsonify(error="The AI service is busy right now. Please try again in a minute."), 503
    except (ValueError, json.JSONDecodeError):
        return jsonify(error="The AI could not read this photo. Try again with the name in focus."), 422

    matches = []
    if read["is_medicine_pack"]:
        try:
            matches = catalog().match(candidates_from_read(read))
        except Exception:
            log.exception("Catalogue match failed")
    return jsonify(read=read, matches=matches, provider=reply.provider)


IST = timezone(timedelta(hours=5, minutes=30))


def _when_text(at: datetime, now: datetime) -> str:
    local, today = at.astimezone(IST), now.astimezone(IST).date()
    day = {0: "today", 1: "tomorrow"}.get((local.date() - today).days, f"on {local:%d %B}")
    return f"{day} at {local.hour % 12 or 12}:{local:%M} {'am' if local.hour < 12 else 'pm'}"


@api.post("/tasks/escalate-calls")
def escalate_calls():
    """Cron (e.g. cron-job.org every 30 min): call caretakers about unconfirmed appointments.

    Needs the X-Cron-Secret header. Push delivery needs FIREBASE_SERVICE_ACCOUNT; without it
    the caretaker call is still logged and shows in the caretaker's call history.
    """
    expected = current_app.config.get("CRON_SECRET") or ""
    if not expected:
        return jsonify(error="CRON_SECRET is not set"), 503
    if not secrets.compare_digest(request.headers.get("X-Cron-Secret", ""), expected):
        return jsonify(error="Forbidden"), 403

    store = task_store()
    now = datetime.now(timezone.utc)
    appts = store.upcoming_call_appointments(now.isoformat(), (now + WINDOW).isoformat())
    logs = store.call_logs_for([a["id"] for a in appts])
    called = []
    for a in appts:
        a = {**a, "scheduled_at": datetime.fromisoformat(str(a["scheduled_at"]).replace("Z", "+00:00"))}
        reason = needs_caretaker_call(a, [l for l in logs if l["appointment_id"] == a["id"]], now)
        if not reason:
            continue
        caretaker = a["patient"]["caretaker_id"]
        script = caretaker_script(a["patient"].get("full_name") or "", a, reason, _when_text(a["scheduled_at"], now))
        call_id = store.add_call_log({"appointment_id": a["id"], "user_id": a["user_id"],
                                      "called_user_id": caretaker, "attempt": 1, "script": script})
        pushed = send_push(store.fcm_token(caretaker),
                           {"type": "call", "call_id": call_id, "appointment_id": a["id"]},
                           title="ResQLife reminder call", body=f"About {a['title']}")
        called.append({"appointment_id": a["id"], "reason": reason, "pushed": pushed})
    return jsonify(checked=len(appts), called=called)
