"""Firebase Cloud Messaging (free) through the HTTP v1 API.

Optional: without FIREBASE_SERVICE_ACCOUNT set, send_push() does nothing and returns False,
and the rest of the app works as before.
"""
from __future__ import annotations

import json
import logging
from functools import lru_cache

import requests
from flask import current_app

log = logging.getLogger(__name__)
SCOPE = "https://www.googleapis.com/auth/firebase.messaging"


@lru_cache(maxsize=1)
def _credentials(raw: str):
    from google.oauth2 import service_account

    info = json.loads(raw)
    return service_account.Credentials.from_service_account_info(info, scopes=[SCOPE]), info["project_id"]


def send_push(token: str | None, data: dict[str, str], title: str | None = None, body: str | None = None) -> bool:
    """High-priority data message to one device. True if FCM accepted it."""
    raw = current_app.config.get("FIREBASE_SERVICE_ACCOUNT")
    if not raw or not token:
        return False
    try:
        from google.auth.transport.requests import Request

        creds, project = _credentials(raw)
        if not creds.valid:
            creds.refresh(Request())
        message = {"token": token, "data": {k: str(v) for k, v in data.items()},
                   "android": {"priority": "high", "ttl": "300s"}}
        if title:
            message["notification"] = {"title": title, "body": body or ""}
        res = requests.post(
            f"https://fcm.googleapis.com/v1/projects/{project}/messages:send",
            headers={"Authorization": f"Bearer {creds.token}"},
            json={"message": message}, timeout=15,
        )
        if res.status_code != 200:
            log.warning("FCM rejected the message: %s %s", res.status_code, res.text[:200])
        return res.status_code == 200
    except Exception:
        log.exception("FCM send failed")
        return False
