# ResQLife

AI-driven emergency response, healthcare management and intelligent reminder app.
Batch-14, CSE-B, Aditya College of Engineering & Technology (AY 2026-27). Guide: Mrs. T.J.L. Sarwani.

The full feasibility study and 15-week plan: [ResQLife_Feasibility_and_Plan.md](ResQLife_Feasibility_and_Plan.md)
(PDF: `ResQLife_Feasibility_and_Plan.pdf`, rebuilt with `python tools/build_plan_pdf.py`).

## Folders

| Folder | What it is |
|---|---|
| `mobile/` | Flutter app (Android + web for quick testing) |
| `backend/` | Flask API: AI (Gemini → Groq), nutrition, report reading, medicine identification, caretaker call escalation, admin dashboard (`/admin`) |
| `backend/scripts/` | `import_medicines.py`: loads the Kaggle Indian medicine dataset into the catalogue |
| `supabase/` | `migrations/0001_init.sql` (whole database, run once) and `seed_medicines.sql` (40 common medicines for testing) |
| `ml/` | Medicine-pack classifier: Colab training script and dataset guide |
| `tools/` | Helper scripts (plan PDF) |

Everything runs on free tiers: Supabase, Firebase Cloud Messaging, Render, Gemini, Groq, OpenStreetMap.

## One-time setup

### 1. Supabase (database, login, file storage)
1. Create a free project at https://supabase.com (region: Mumbai).
2. **SQL Editor → New query** → paste all of `supabase/migrations/0001_init.sql` → **Run**. Then do the same for each later file in `supabase/migrations/` in number order (`0002_…`, …).
3. **Authentication → Sign In / Providers → Email**: for development, turn **off** "Confirm email" so sign-up logs straight in.
4. **Project Settings → API Keys**: copy the project URL, the **publishable** key (for the app) and the **secret** key (for the backend only).
5. Optional, to try medicine identification right away: run `supabase/seed_medicines.sql` the same way.
6. To make yourself admin after signing up in the app, run in the SQL editor:
   `update public.profiles set role = 'admin' where id = (select id from auth.users where email = 'you@example.com');`

### 2. Free AI keys
- Gemini: https://aistudio.google.com/apikey (no card needed)
- Groq (fallback): https://console.groq.com/keys

### 3. Backend
```powershell
cd backend
python -m venv .venv
.venv\Scripts\pip install -r requirements.txt
copy .env.example .env        # then fill in the values
.venv\Scripts\python -m pytest
.venv\Scripts\python -m app.llm "Suggest a healthy breakfast"   # checks the AI keys
.venv\Scripts\python run.py   # http://localhost:5000/health
```

Admin dashboard: http://localhost:5000/admin (sign in with an account whose role is admin).

### 4. Mobile app
```powershell
cd mobile
copy env.example.json env.json   # then fill in the Supabase URL and publishable key
flutter pub get
flutter run -d chrome --dart-define-from-file=env.json     # quick test in the browser
flutter run --dart-define-from-file=env.json                # on a connected Android phone
flutter build apk --dart-define-from-file=env.json          # APK to share
```
Android builds need the Android SDK: install **Android Studio**, open it once to finish the SDK setup,
then run `flutter doctor --android-licenses`.

### 5. Later (not needed to start)
- **Full medicine catalogue:** download the "A-Z Medicine Dataset of India" CSV from Kaggle (free account), then
  `backend\.venv\Scripts\python -m scripts.import_medicines path\to\A_Z_medicines_dataset_of_India.csv`
- **Deploy the backend** on Render (free) with the blueprint in `render.yaml`: Render dashboard → **New → Blueprint** →
  pick this repository → fill in the Supabase, Gemini and Groq values from `backend/.env`. Every push to `main`
  redeploys. Copy `mobile/env.json` to `mobile/env.prod.json` (not committed), set `BACKEND_URL` to the Render URL,
  and build with `--dart-define-from-file=env.prod.json`. The free plan sleeps after 15 minutes without requests,
  so the first request after that takes about a minute.
- **Caretaker call escalation:** a free cron-job.org job every 30 minutes: `POST https://<render-url>/tasks/escalate-calls`
  with header `X-Cron-Secret: <CRON_SECRET>`.
- **Firebase** (free) for push messages to caretakers and donors: create a project, then put the service account JSON in
  `FIREBASE_SERVICE_ACCOUNT`. The phone side of push is the remaining integration step.
- **Medicine classifier:** see [ml/README.md](ml/README.md).

## Setup checklist (first run, about 1 hour)

- [ ] Supabase: create the project (Mumbai), run the files in `supabase/migrations/` in order, then `seed_medicines.sql`
- [ ] Supabase: Authentication → Email → turn off "Confirm email"
- [ ] Copy URL + publishable key → `mobile/env.json`; URL + secret key → `backend/.env`
- [ ] Gemini key and Groq key → `backend/.env`; also fill `CRON_SECRET` and `FLASK_SECRET_KEY` (any long random strings)
- [ ] `backend`: `pip install -r requirements.txt`, `pytest`, `python -m app.llm "hello"`, `python run.py`
- [ ] `mobile`: `flutter run -d chrome --dart-define-from-file=env.json`, sign up, finish the profile
- [ ] Make your account admin (SQL in step 1.6), open http://localhost:5000/admin
- [ ] Install Android Studio, finish the SDK setup, `flutter doctor --android-licenses`, run on a phone
- [ ] On the phone: allow notifications, add a medicine for 2 minutes from now, add an appointment for tomorrow and use **AI reminder calls → Test call**

## Progress

| Week | Status | Work |
|---|---|---|
| 1-2 | Done | Plan, database schema for all modules (with row-level security), backend with Gemini/Groq AI fallback, Flutter app with sign-up/sign-in, profile onboarding, emergency contacts, emergency card and home dashboard |
| 3-4 | Done (ahead) | Medicines with local alarms (Taken/Snooze, adherence, stock, expiry), checkups and appointments, health records vault with AI reading of reports and prescriptions |
| 5-7 | Done (ahead) | SOS (countdown, location, SMS, 108), blood donation (eligibility, compatibility, matching, accept-to-share contacts), ambulance (patient tracking + driver mode) |
| 8 | Done (ahead) | Admin dashboard: overview, live map, requests, SOS log, ambulance verification, roles, call outcomes, audit log |
| 9 | Done (ahead) | AI reminder calls: full-screen call alarm, spoken reminder in English/Telugu/Hindi, voice reply understanding, retries, call history, caretaker escalation task |
| 11 | Done (ahead) | Nutrition: targets, 7-day AI meal plan within the targets with a built-in fallback, food–medicine cautions |
| 12 | Done (ahead) | Medicine identification: on-phone OCR + catalogue match, AI fallback, add to reminders; classifier training script |
| Open | To do | Run everything against a real Supabase project and phone; Firebase push on the phone; report trend charts; collect the medicine photo dataset and train the classifier; testing chapter and report |

Checks today: backend 75 tests pass; Flutter analyzer clean and 29 tests pass; web build compiles; SQL parses.
