"""Development server:  .venv\\Scripts\\python run.py   ->  http://localhost:5000/health
Production (Render):   gunicorn run:app
"""
from app import create_app

app = create_app()

if __name__ == "__main__":
    app.run(host="0.0.0.0", port=5000, debug=True)
