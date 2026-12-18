import logging

from flask import Flask

from .config import Config


def create_app(overrides: dict | None = None) -> Flask:
    app = Flask(__name__)
    app.config.from_object(Config)
    if overrides:
        app.config.update(overrides)

    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s")

    from .admin import init_admin
    from .routes import api
    app.register_blueprint(api)
    init_admin(app)
    return app
