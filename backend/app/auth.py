"""`@require_user`: only lets through requests carrying a valid Supabase access token.

The mobile app sends `Authorization: Bearer <access token>` from its Supabase session.
Tests swap the verifier through app.config["TOKEN_VERIFIER"].
"""
from functools import wraps

from flask import current_app, g, jsonify, request

from .supabase_client import verify_access_token


def require_user(view):
    @wraps(view)
    def wrapper(*args, **kwargs):
        header = request.headers.get("Authorization", "")
        if not header.startswith("Bearer "):
            return jsonify(error="Missing bearer token"), 401
        verifier = current_app.config.get("TOKEN_VERIFIER", verify_access_token)
        user = verifier(header.removeprefix("Bearer ").strip())
        if user is None:
            return jsonify(error="Invalid or expired token"), 401
        g.user = user
        return view(*args, **kwargs)

    return wrapper
