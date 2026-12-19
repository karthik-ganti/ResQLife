"""Admin dashboard: server-rendered pages at /admin for users with role 'admin'.

Sign-in uses the admin's normal ResQLife email and password. The role is checked again on
every request, so removing someone's admin role locks them out at once. Every change made
here is written to audit_log.
"""
from __future__ import annotations

import secrets
from datetime import datetime, timedelta, timezone
from functools import wraps

from flask import (Blueprint, abort, current_app, flash, g, redirect, render_template, request,
                   session, url_for)

from .store import ROLES, SupabaseAdminStore

admin = Blueprint("admin", __name__, url_prefix="/admin", template_folder="templates", static_folder="static")


def store():
    return current_app.config.get("ADMIN_STORE") or SupabaseAdminStore()


IST = timezone(timedelta(hours=5, minutes=30))


@admin.app_template_filter("fmt_time")
def fmt_time(value) -> str:
    """'2026-12-18T09:35:00+00:00' -> '18 Dec 2026, 3:05 pm' in Indian time."""
    try:
        dt = datetime.fromisoformat(str(value).replace("Z", "+00:00"))
    except ValueError:
        return str(value)
    if dt.tzinfo is None:
        return dt.strftime("%d %b %Y")
    dt = dt.astimezone(IST)
    return f"{dt:%d %b %Y}, {dt.hour % 12 or 12}:{dt:%M} {'am' if dt.hour < 12 else 'pm'}"


def _csrf_token() -> str:
    if "csrf" not in session:
        session["csrf"] = secrets.token_urlsafe(24)
    return session["csrf"]


@admin.app_context_processor
def _template_globals():
    return {"csrf_token": _csrf_token}


@admin.before_request
def _check_csrf():
    if request.method == "POST":
        sent = request.form.get("csrf", "")
        if not sent or not secrets.compare_digest(sent, session.get("csrf", "")):
            abort(400, "Form expired. Go back, reload the page and try again.")


def admin_required(view):
    @wraps(view)
    def wrapper(*args, **kwargs):
        uid = session.get("admin_id")
        person = store().get_admin(uid) if uid else None
        if person is None:
            session.pop("admin_id", None)
            return redirect(url_for("admin.login", next=request.path))
        g.admin = person
        return view(*args, **kwargs)

    return wrapper


@admin.route("/login", methods=["GET", "POST"])
def login():
    if request.method == "POST":
        email = request.form.get("email", "").strip()
        password = request.form.get("password", "")
        uid = store().sign_in(email, password) if email and password else None
        if uid and store().get_admin(uid):
            csrf = session.get("csrf")
            session.clear()  # new session on sign-in
            session.permanent = True
            session["admin_id"] = uid
            if csrf:
                session["csrf"] = csrf
            target = request.args.get("next") or ""
            return redirect(target if target.startswith("/admin") else url_for("admin.dashboard"))
        flash("Wrong email or password, or this account is not an admin.", "error")
    return render_template("admin/login.html")


@admin.post("/logout")
def logout():
    session.clear()
    return redirect(url_for("admin.login"))


@admin.get("/")
@admin_required
def dashboard():
    s = store()
    return render_template("admin/dashboard.html", stats=s.overview(), sos=s.sos_events(limit=8),
                           blood=s.blood_requests(limit=8), rides=s.ambulance_requests(limit=8))


@admin.get("/users")
@admin_required
def users():
    q = request.args.get("q", "").strip()[:60]
    return render_template("admin/users.html", users=store().users(q), q=q, roles=ROLES)


@admin.post("/users/<user_id>/role")
@admin_required
def set_role(user_id):
    role = request.form.get("role", "")
    if role not in ROLES:
        abort(400, "Unknown role")
    if user_id == g.admin["id"] and role != "admin":
        flash("You cannot remove your own admin role.", "error")
        return redirect(url_for("admin.users"))
    s = store()
    s.set_role(user_id, role)
    s.log(g.admin["id"], "set_role", "profiles", user_id, {"role": role})
    flash(f"Role changed to {role}.", "ok")
    return redirect(url_for("admin.users", q=request.form.get("q", "")))


@admin.get("/ambulances")
@admin_required
def ambulances():
    return render_template("admin/ambulances.html", ambulances=store().ambulances())


@admin.post("/ambulances/<ambulance_id>/verify")
@admin_required
def verify_ambulance(ambulance_id):
    verified = request.form.get("verified") == "1"
    s = store()
    s.set_verified(ambulance_id, verified)
    s.log(g.admin["id"], "verify_ambulance" if verified else "unverify_ambulance", "ambulances", ambulance_id)
    flash("Ambulance verified." if verified else "Verification removed; the ambulance is now offline.", "ok")
    return redirect(url_for("admin.ambulances"))


@admin.get("/requests")
@admin_required
def requests_page():
    s = store()
    return render_template("admin/requests.html", blood=s.blood_requests(), rides=s.ambulance_requests())


@admin.get("/sos")
@admin_required
def sos():
    return render_template("admin/sos.html", events=store().sos_events(limit=200))


@admin.get("/calls")
@admin_required
def calls():
    rows = store().call_logs()
    answered = sum(1 for c in rows if c.get("outcome") == "answered")
    confirmed = sum(1 for c in rows if c.get("response") == "confirm")
    return render_template("admin/calls.html", calls=rows, answered=answered, confirmed=confirmed)


@admin.get("/map")
@admin_required
def live_map():
    return render_template("admin/map.html", points=store().map_points())


@admin.get("/audit")
@admin_required
def audit():
    return render_template("admin/audit.html", entries=store().audit())


def init_admin(app):
    """Session settings for the dashboard cookie."""
    app.config.setdefault("PERMANENT_SESSION_LIFETIME", timedelta(hours=8))
    app.config.setdefault("SESSION_COOKIE_HTTPONLY", True)
    app.config.setdefault("SESSION_COOKIE_SAMESITE", "Lax")
    if not app.config.get("SECRET_KEY"):
        if not (app.debug or app.testing):
            app.logger.warning("FLASK_SECRET_KEY is not set: admin sessions reset on every restart")
        app.config["SECRET_KEY"] = secrets.token_urlsafe(32)
    app.register_blueprint(admin)
