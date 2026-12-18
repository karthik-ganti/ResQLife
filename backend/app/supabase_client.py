"""Server-side Supabase client (secret key) and access-token verification."""
from functools import lru_cache

from flask import current_app
from supabase import Client, create_client


@lru_cache(maxsize=1)
def _client(url: str, key: str) -> Client:
    return create_client(url, key)


def admin_client() -> Client:
    """Supabase client with the secret key. Bypasses RLS: always filter by user id yourself."""
    url = current_app.config["SUPABASE_URL"]
    key = current_app.config["SUPABASE_SECRET_KEY"]
    if not url or not key:
        raise RuntimeError("SUPABASE_URL and SUPABASE_SECRET_KEY must be set (see backend/.env.example)")
    return _client(url, key)


def verify_access_token(token: str) -> dict | None:
    """Return {'id', 'email'} for a valid Supabase access token, else None."""
    try:
        response = admin_client().auth.get_user(token)
    except Exception:  # expired, malformed or revoked tokens all raise
        return None
    if response is None or response.user is None:
        return None
    return {"id": response.user.id, "email": response.user.email}
