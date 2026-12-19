import logging
import re

from flask import Flask, request

from .config import Config

_LOCAL_ORIGIN = re.compile(r"^http://(localhost|127\.0\.0\.1)(:\d+)?$")


def _allowed_origin(app: Flask, origin: str | None) -> bool:
    """The web build in Chrome runs on another port: allow localhost, plus ALLOWED_ORIGINS."""
    if not origin:
        return False
    return bool(_LOCAL_ORIGIN.match(origin)) or origin in app.config["ALLOWED_ORIGINS"]


def create_app(overrides: dict | None = None) -> Flask:
    app = Flask(__name__)
    app.config.from_object(Config)
    if overrides:
        app.config.update(overrides)

    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s")

    @app.before_request
    def _preflight():
        # Browsers send OPTIONS before cross-origin API calls; answer it before the login check.
        if request.method == "OPTIONS" and request.path.startswith("/api/"):
            return "", 204

    @app.after_request
    def _cors(response):
        origin = request.headers.get("Origin")
        if request.path.startswith("/api/") and _allowed_origin(app, origin):
            response.headers["Access-Control-Allow-Origin"] = origin
            response.headers["Access-Control-Allow-Headers"] = "Authorization, Content-Type"
            response.headers["Access-Control-Allow-Methods"] = "GET, POST, OPTIONS"
            response.headers["Access-Control-Max-Age"] = "3600"
            response.headers["Vary"] = "Origin"
        return response

    from .admin import init_admin
    from .routes import api
    app.register_blueprint(api)
    init_admin(app)
    return app
