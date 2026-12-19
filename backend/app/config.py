"""Settings, read from environment variables (or backend/.env during development)."""
import os

from dotenv import load_dotenv

load_dotenv()


class Config:
    # Supabase: URL and the *secret* (service role) key. The secret key bypasses row-level
    # security, so it must only ever live on the server, never in the mobile app.
    SUPABASE_URL = os.getenv("SUPABASE_URL", "")
    SUPABASE_SECRET_KEY = os.getenv("SUPABASE_SECRET_KEY", "")

    # Free LLM providers, tried in this order.
    GEMINI_API_KEY = os.getenv("GEMINI_API_KEY", "")
    GEMINI_MODEL = os.getenv("GEMINI_MODEL", "gemini-3.5-flash-lite")
    GEMINI_FALLBACK_MODEL = os.getenv("GEMINI_FALLBACK_MODEL", "gemini-3.1-flash-lite")
    GROQ_API_KEY = os.getenv("GROQ_API_KEY", "")
    GROQ_MODEL = os.getenv("GROQ_MODEL", "openai/gpt-oss-120b")

    # Shared secret the free cron service sends to /tasks/* endpoints.
    CRON_SECRET = os.getenv("CRON_SECRET", "")

    # Optional: Firebase service account JSON (one line) for push to caretakers' phones.
    FIREBASE_SERVICE_ACCOUNT = os.getenv("FIREBASE_SERVICE_ACCOUNT", "")

    # Signs the admin dashboard's session cookie. Any long random string; keep it secret.
    SECRET_KEY = os.getenv("FLASK_SECRET_KEY", "")
    # True on Render (HTTPS), so the admin cookie is never sent over plain HTTP.
    SESSION_COOKIE_SECURE = os.getenv("SESSION_COOKIE_SECURE", "false").lower() == "true"

    # Web origins allowed to call /api/* besides localhost (comma-separated), e.g. a hosted web build.
    ALLOWED_ORIGINS = [o.strip() for o in os.getenv("ALLOWED_ORIGINS", "").split(",") if o.strip()]

    MAX_CONTENT_LENGTH = 10 * 1024 * 1024  # 10 MB uploads (report PDFs, photos)
