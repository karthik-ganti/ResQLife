# ResQLife: Feasibility Study and Development Plan

**Project:** ResQLife, an AI-Driven Integrated Emergency Response, Healthcare Management and Intelligent Reminder System

**Batch:** 14, CSE-B (AY 2026-27) | **Guide:** Mrs. T.J.L. Sarwani | **Prepared:** 18 Dec 2026

The approved abstract lists 7 modules. This plan adds 3 more:

| # | Module | Source |
|---|---|---|
| 1 | Ambulance assistance (nearby ambulances, request and track status) | Abstract |
| 2 | Blood donation management (donor matching by blood group, location, eligibility) | Abstract |
| 3 | SOS emergency alert (live location to contacts and responders) | Abstract |
| 4 | Medicine reminders | Abstract |
| 5 | Monthly health checkup reminders | Abstract |
| 6 | AI-powered appointment reminder calls (records confirm or callback) | Abstract |
| 7 | Admin dashboard | Abstract |
| 8 | **Health records vault**: medical reports and medicine details stored and summarised | New |
| 9 | **AI personalised food and nutrition assistant** | New |
| 10 | **Medicine identification from a photo** | New |

> The file `CSE-D BATCH-13 REVIEW-1.pptx` in this folder is another batch's Review-1 deck (PhishGuard). It is useful only as a template for the slide order the department expects at Review-1. See section 7.

---

## 1. Overall verdict

**Feasible as a working academic prototype in about 15 weeks**, with three honest limits that should be stated in the report and at reviews:

1. **Ambulances are simulated.** No public API exists to dispatch real 108/private ambulances. The app registers ambulance drivers as a user role. Drivers share live GPS, and requests go to the nearest available one. A one-tap "Call 108" button covers real emergencies.
2. **AI calls ring inside the app, not on the normal phone line.** Every call over the mobile network is billed by a telecom carrier, so no free method exists for an automated call to an ordinary phone number. ResQLife instead sends an internet push that rings the phone with a full-screen incoming-call screen, even on the lock screen. The phone's own text-to-speech speaks the reminder, and the patient answers by voice or by tapping. This costs ₹0. It needs the app installed and internet. Calls to ordinary numbers through a paid telephony provider are listed as future scope.
3. **Medicine identification works on the strip or box, not on loose tablets.** Reading the printed name (OCR) and matching it against an Indian medicine database is reliable. Telling apart loose white tablets from a photo is still a research problem and should be listed as future scope.

Everything else is standard mobile and backend work with free-tier services.

---

## 2. Feasibility by module

Rating: **High** = standard, low risk; **Medium** = doable with known workarounds; **Low** = not recommended in this timeframe.

| # | Module | Technical | How it is built | Main risk and mitigation |
|---|---|---|---|---|
| 1 | Ambulance | Medium | Driver role shares GPS through Supabase Realtime. Nearest available driver is found with a PostGIS distance query. Request states: Requested → Accepted → En route → Arrived → Completed. Nearby hospitals come from OpenStreetMap (Overpass API). | No real fleet, so seed 5–10 demo drivers (team phones). |
| 2 | Blood donation | High | Donor profile has blood group, location, last donation date and availability. Eligibility rules: age 18–65, weight ≥ 45 kg, ≥ 90 days since last donation for men and ≥ 120 days for women. A compatibility matrix (e.g. O− gives to all) ranks eligible donors by distance. Matched donors get a push notification and accept or decline. | Few real donors, so seed demo data and keep donor numbers hidden until the donor accepts. |
| 3 | SOS | High | One tap (or shake) sends the live location link to emergency contacts by SMS, plus a push to contacts who have the app. Optional: also creates an ambulance request. Includes an emergency card (blood group, allergies, current medicines). | Android limits direct SMS sending in Play Store apps. The APK (installed directly, not through the Play Store) sends the SMS from the user's own SIM. This is free to the project and uses the user's normal SMS plan. A fallback opens the phone's SMS app with the message pre-filled. No paid SMS service is needed. |
| 4 | Medicine reminders | High | Local scheduled notifications with Taken / Snooze / Skip actions, plus an adherence log and refill and expiry alerts. | Android 12+ battery saving can delay alarms. Request the exact-alarm permission and ask the user to exempt the app from battery optimisation. |
| 5 | Checkup reminders | High | Same engine as module 4, with monthly or custom repeats and doctor and hospital details. | None. |
| 6 | AI reminder calls | Medium | **Free in-app call.** A server job finds appointments due in the next 24 h and sends a high-priority FCM push. The phone rings with a full-screen incoming-call screen (`flutter_callkit_incoming`), even when locked or the app is closed. On answer, on-device text-to-speech (`flutter_tts`, English/Telugu/Hindi) says: "You have an appointment with Dr. X tomorrow at 10 AM. Say *confirm* or *call back*." On-device speech-to-text (`speech_to_text`) or Confirm / Call-back buttons capture the answer. It is saved to `call_logs` and shown to the admin. Unanswered calls retry twice, then alert the caretaker's phone. The LLM writes the message in the patient's language. A callback request shows up for the admin, who rings back from their own phone. | Patient must have the app and internet. For elderly users without a smartphone, the call goes to a linked caretaker. Android 14 requires the user to allow "full-screen notifications" once for an APK installed outside the Play Store; the app shows a setup prompt for it. |
| 7 | Admin dashboard | High | Web dashboard: users, donors, ambulance requests (live map), SOS log, call outcomes, analytics charts. | None. |
| 8 | Health records vault | High | Upload a report or prescription (PDF or photo) to private storage. The AI extracts structured values (test, value, unit, reference range, high/low flag) and a plain-language summary. Trend charts cover values like HbA1c and sugar. A prescription can be turned into medicine reminders after the user confirms it. A medicine list stores dosage, timing, prescribing doctor and expiry. | Sensitive data: use row-level security (each user sees only their own rows), signed download links that expire, and a consent screen before sending anything to the AI. |
| 9 | Nutrition assistant | High | The user profile (age, sex, height, weight, activity, veg/non-veg, allergies, conditions) gives BMR (Mifflin-St Jeor) and daily calorie needs. Rule-based limits apply by condition (diabetes, BP, cholesterol, kidney). Food data comes from the Indian Food Composition Tables (IFCT 2017, NIN). The LLM produces a 7-day Indian meal plan and chat answers within those limits, reading the user's latest report values (module 8) and current medicines. A curated table flags common food–medicine interactions. | Health advice risk: rules cap the AI output, every screen carries a disclaimer, and the assistant never changes medicine doses. |
| 10 | Medicine ID by image | Medium | **Primary:** on-device OCR (Google ML Kit) reads the strip or box. Fuzzy matching against the Kaggle "A–Z Medicine Dataset of India" (~250k products: name, composition, manufacturer, uses, side effects) finds the product. **Fallback:** the AI vision model reads the label when OCR is weak. **ML component:** a MobileNetV3 / EfficientNet-B0 classifier trained on the team's own photos of 25–40 common medicine packs (Dolo-650, Pan-40 and similar), run on-device. It is reported with accuracy and a confusion matrix. The result can go straight into "Add to my medicines / set reminder". | Loose tablets are excluded (see section 1). Collecting the dataset takes 1–2 weeks of team effort. |

### Other feasibility dimensions

| Dimension | Verdict | Notes |
|---|---|---|
| **Economic** | Feasible at ₹0 | Every service runs on a free tier (see section 4). No Play Store fee is needed; install the APK directly. |
| **Operational** | Feasible | Simple role-based app (Patient, Donor, Ambulance driver, Admin). Telugu UI text is a stretch goal. |
| **Legal / ethical** | Feasible with safeguards | Follow India's DPDP Act 2023 principles: explicit consent, data used only for its stated purpose, delete-my-data option. Show medical disclaimers ("not a substitute for a doctor or 108"). AI calls only to users who opted in. Personal identifiers are never sent to the free AI APIs. |
| **Schedule** | Feasible, but tight for 10 modules | AI features start only after the core modules work. A stretch list is defined so scope can be cut without failing a review. |

---

## 3. Recommended technology stack

| Layer | Choice | Why |
|---|---|---|
| Mobile app | **Flutter** (Android first; iOS possible later) | One codebase, mature plugins for maps, camera, notifications, ML Kit and TFLite. |
| Auth, database, file storage, realtime | **Supabase** (free tier): Postgres + PostGIS, Auth (email + password; phone OTP would need a paid SMS provider), private Storage buckets, Realtime | One database for both app and admin. PostGIS handles "nearest donor/ambulance". Realtime handles live ambulance tracking. Row-level security protects health data. |
| Push notifications | **Firebase Cloud Messaging** (free) | Standard way to push to Android, and what triggers the in-app AI call. Only FCM is used from Firebase. |
| Backend / AI service | **Python Flask** on Render (free tier) | Runs the LLM calls, medicine matching, call scheduler, call outcomes and admin dashboard. |
| Admin dashboard | Flask + Jinja + Chart.js + Leaflet map | Same backend, no extra hosting. |
| Maps | **OpenStreetMap** (flutter_map, Leaflet, Overpass API) | Free, no billing card needed (Google Places needs one). |
| AI calls | **In-app call**: FCM push + `flutter_callkit_incoming` + `flutter_tts` + `speech_to_text` | ₹0. Rings like a real call; voice and speech recognition run on the phone. |
| LLM (nutrition, report extraction, label reading, call script) | **Primary: Google Gemini API free tier** (key from Google AI Studio, no card). It reads images and PDFs, so it also covers report extraction and label reading. **Fallback: Groq free tier** (open models, text only, very fast). The backend has one `ask_llm()` function that tries Gemini, then Groq, so the provider can be swapped without touching app code. | Free. Use the current Flash model shown in AI Studio. |
| LLM paid upgrade (optional) | Claude API: `claude-opus-5-5` ($4 / $20 per million input/output tokens) or the cheaper `claude-haiku-5-5` ($0.10 / $0.50) | Only if free limits are too tight or for the final demo. |
| On-device ML | Google ML Kit text recognition; TensorFlow Lite for the medicine-pack classifier | Free, offline and fast. |
| ML training | Python, TensorFlow/Keras (transfer learning), Google Colab GPU | Free GPU. |

**Render free-tier caveat:** the server sleeps after 15 minutes idle. A free external cron (cron-job.org) calls `/tasks/dispatch` every 5 minutes. That keeps it awake and runs the reminder-call job.

**Free LLM tier caveats:**

- **Limits are small and change without notice.** Check the live numbers in the AI Studio and Groq consoles. Keep AI calls low by doing calorie maths, rules and medicine matching in plain code. Cache each generated meal plan for a week. The nutrition module also has a no-AI fallback: a rule-based meal plan built from the IFCT food table.
- **Gemini's free tier may use your data.** Google may use free-tier prompts to improve its products, and human reviewers may read them. Never send names, phone numbers or addresses: send only age, sex, conditions and test values. Use demo data, and say this on the consent screen.

**Supabase free-tier caveat:** projects pause after 7 days with no activity. Use the app at least weekly, especially before reviews.

### Architecture

```
            ┌───────────────────────── Flutter App ─────────────────────────┐
            │ Patient · Donor · Ambulance driver roles                       │
            │ Local reminders · ML Kit OCR · TFLite medicine classifier      │
            │ GPS · Camera · SOS (shake / button)                            │
            └──────┬───────────────────────────┬──────────────────────┬─────┘
                   │ auth, CRUD, realtime       │ AI / ML requests     │ push
                   ▼                            ▼                      │
     ┌──────────── Supabase ───────────┐   ┌──────── Flask API (Render) ───────┐
     │ Postgres + PostGIS + RLS        │◄──│ /ai/nutrition  /ai/report-extract │
     │ Storage (private reports)       │   │ /medicine/identify (fuzzy match)  │
     │ Realtime (ambulance location)   │   │ /calls/* in-app call outcomes     │
     │ Auth                            │   │ /tasks/dispatch (cron)            │
     └─────────────────────────────────┘   │ /admin dashboard (Jinja)          │
                                           └───┬─────────┬──────────┬──────────┘
                                               ▼         ▼          ▼
                                          Gemini API  Groq API   FCM push
                                          (free)      (fallback) (rings in-app call)
```

### Core tables (Postgres)

`profiles` (role, blood group, DOB, sex, height, weight, conditions, allergies, emergency contacts) · `donors` (availability, last donation, location) · `blood_requests` / `donor_responses` · `ambulances` (driver, vehicle, status, location) · `ambulance_requests` (status history) · `sos_events` · `medicines` (name, composition, dose, schedule, stock, expiry) · `dose_logs` · `appointments` / `checkups` · `call_logs` (appointment, attempt no., rang/answered/missed, response: confirm/callback, speech text) · `reports` (file path, type, date, AI summary) · `report_values` (test, value, unit, range, flag) · `meal_plans` · `medicine_catalog` (imported Kaggle dataset) · `audit_log`.

---

## 4. Cost estimate

| Item | Cost |
|---|---|
| Supabase, Firebase FCM, Render, OpenStreetMap, ML Kit, Colab | ₹0 (free tiers) |
| AI calls (in-app call, on-device voice and speech recognition) | ₹0 |
| LLM: Gemini free tier + Groq free tier | ₹0 |
| Optional paid LLM (Claude) for the final demo | About $1–5, only if chosen |
| Play Store developer account | Not needed (APK install) |
| **Total** | **₹0** (optional upgrades under ₹500) |

---

## 5. Scope tiers

| Tier | Contents | Needed by |
|---|---|---|
| **Must (core)** | Auth and roles, profile and emergency card, modules 1–5, health records vault (upload, view, medicine list), basic admin | Review-2 |
| **Must (AI)** | AI reminder calls, report value extraction and summary, nutrition assistant, medicine ID (OCR + DB match + trained classifier) | Review-3 / final |
| **Stretch** | Telugu UI and calls, food-photo calorie estimation, two-way conversational voice agent, offline SOS by SMS only, wearable or step data | Only if ahead of schedule |

---

## 6. Week-by-week plan (15 weeks)

Dates assume the final demo and report are due in early April 2027. **Confirm the actual Review-2, Review-3 and submission dates with the guide and shift these weeks to match.**

| Week | Dates | Work | Deliverable |
|---|---|---|---|
| 1 | 21–27 Dec | Requirements (SRS), use-case and DFD diagrams, DB schema, UI wireframes (Figma), Review-1 deck | **Review-1 ready** |
| 2 | 28 Dec–3 Jan | Flutter project, Supabase setup, auth (email + password), roles, profile and emergency card, Flask skeleton deployed on Render | Login works end to end |
| 3 | 4–10 Jan | Medicine list and reminders engine (local notifications, Taken/Snooze/Skip, adherence log), checkup and appointment reminders | Modules 4, 5 |
| 4 | 11–17 Jan | Health records vault: upload to private storage, viewer, tagging; prescription → reminders (manual entry first) | Module 8 (storage part) |
| 5 | 18–24 Jan | SOS: shake/button, live location link, SMS and push to contacts, SOS log | Module 3 |
| 6 | 25–31 Jan | Blood donation: donor registration, eligibility rules, compatibility matrix, PostGIS matching, request and response flow, push to donors | Module 2 |
| 7 | 1–7 Feb | Ambulance: driver app mode, live GPS by Realtime, nearest-available dispatch, status tracking on map, nearby hospitals from OSM, Call-108 button | Module 1 |
| 8 | 8–14 Feb | Admin dashboard v1 (users, requests, live map, SOS log). Start photographing medicine packs for the dataset (the whole team, in parallel). | Module 7, **Review-2 demo of core** |
| 9 | 15–21 Feb | AI reminder calls: scheduler job, FCM push → full-screen in-app call, TTS script (English/Telugu), voice/button response, retries, caretaker escalation, outcome saved to `call_logs` and shown in admin | Module 6 |
| 10 | 22–28 Feb | Report AI: PDF/photo → structured values + plain summary (Gemini, JSON output), trend charts, prescription auto-extract → confirm → reminders | Module 8 (AI part) |
| 11 | 1–7 Mar | Nutrition assistant: BMR/calorie calculation, condition rules, IFCT food data, 7-day meal plan, chat, food–medicine interaction flags, disclaimers | Module 9 |
| 12 | 8–14 Mar | Medicine ID: ML Kit OCR → fuzzy match on Indian medicine DB; Gemini vision fallback; train MobileNetV3 classifier in Colab → TFLite in app; accuracy and confusion matrix | Module 10 |
| 13 | 15–21 Mar | Integration and hardening: RLS policies, consent screens, error states, notifications on real devices, load demo data | Feature-complete build |
| 14 | 22–28 Mar | Testing: unit tests (matching, eligibility, BMR), test-case table, usability test with ~10 users, ML metrics, screenshots | Test report |
| 15 | 29 Mar–4 Apr | Project report (chapters below), final PPT, demo video, signed APK, user manual | **Final submission** |

### Suggested module ownership (for the report and viva)

Each student should be able to explain their modules in depth:

| Student | Modules |
|---|---|
| Student 1 | Ambulance (1), SOS (3), maps and location |
| Student 2 | Blood donation (2), Admin dashboard (7) |
| Student 3 | Reminders (4, 5), AI calls (6) |
| Student 4 | Records vault (8), Nutrition (9), Medicine ID (10) |

---

## 7. Review-1 deck outline

This follows the slide order of the Batch-13 template in this folder:

1. Title: ResQLife, batch, guide, team
2. Abstract
3. Problem statement: delayed ambulance access, scattered donor information, missed medicines and appointments, elderly patients, health records spread across paper files, no personalised diet guidance, unidentified medicines
4. Motivation
5. Existing systems and drawbacks: 108 phone line only, separate blood-bank apps (e.g. e-RaktKosh), generic reminder apps with no calling, no single integrated platform, no AI personalisation
6. Proposed system: the 10 modules
7. System architecture (diagram from section 3)
8. Technology stack and modules timeline
9. Thank you

---

## 8. Final report chapter outline

1. Introduction (background, problem, objectives, scope)
2. Literature survey (8–12 papers: emergency response apps, donor matching, medication adherence, IVR reminders, AI diet recommendation, pill/medicine image recognition)
3. System analysis (existing vs proposed, feasibility: this document, SRS)
4. System design (architecture, use-case, class, sequence, activity diagrams, ER diagram, DFD level 0/1)
5. Implementation (module-wise, with algorithms: Haversine/PostGIS matching, eligibility rules, BMR, OCR + fuzzy matching, CNN transfer learning, call flow)
6. Testing (test cases, ML metrics, usability results)
7. Results and screenshots
8. Conclusion and future scope (real 108 integration, loose-pill recognition, wearables, multilingual voice agent, hospital API integration)

---

## 9. Key risks

| Risk | Likelihood | Mitigation |
|---|---|---|
| Ten modules is a lot of scope | High | Core first. AI work starts in week 9. Stretch items are cut first. |
| Background alarms killed on some phones (Xiaomi, Vivo, Oppo) | Medium | Exact-alarm permission, battery-optimisation prompt, test on team phones early (week 3). |
| Free LLM limits hit during a review demo | Medium | Gemini → Groq fallback, cached results, no-AI rule-based fallback. Warm up the demo account the day before. |
| In-app call blocked by phone settings (full-screen notifications, battery saver) | Medium | First-run setup screen walks the user through permissions; test on every team phone in week 9. |
| Medicine dataset collection slips | Medium | Start photographing in week 8; 25 classes minimum; OCR path works without the classifier. |
| Free tiers sleeping or pausing before a review | Medium | Cron keeps Render awake; open the app the day before every review. |
| AI gives unsafe health advice | Low–Medium | Rule-based limits on output, disclaimers, never adjusts doses, "consult your doctor" on flagged values. |

---

## 10. Project structure and progress

| Folder | Contents |
|---|---|
| `mobile/` | Flutter app (Android, plus web for quick testing in Chrome) |
| `backend/` | Flask API: `ask_llm()` with Gemini → Groq fallback, nutrition targets and meal plans, report reading, medicine identification, caretaker call escalation (cron), admin dashboard at `/admin`, medicine dataset importer |
| `supabase/` | `migrations/0001_init.sql`: the complete database (tables, PostGIS matching, row-level security, storage, realtime). `seed_medicines.sql`: 40 common medicines to try identification before the full dataset import |
| `ml/` | Colab training script for the medicine-pack classifier (MobileNetV3 → TFLite) and the dataset collection guide |
| `tools/` | Script that rebuilds this PDF |

**Status on 18 Dec 2026: the code for all 10 modules is written, ahead of the 15-week plan.**

| Module | Built | Still to do |
|---|---|---|
| Login, profile, emergency card | Email sign-up, onboarding (health details, contacts, AI consent), emergency card | – |
| 1. Ambulance | Patient: nearest verified ambulances (PostGIS), request, live tracking on OSM map. Driver: duty on/off, GPS every 15 s, accept and status steps | Test with two phones |
| 2. Blood donation | Donor registration with eligibility rules (age, weight, 90/120-day gap), compatibility matrix, request → matched donors see it in their app, contacts shared only after a donor accepts | Push alerts to donors need Firebase |
| 3. SOS | Big button, 5-second cancel, location link, SMS to contacts from the user's own SIM, 108 call, SOS log | – |
| 4. Medicine reminders | Schedules, local alarms with Taken/Snooze, adherence, stock and expiry warnings | Test on a real phone |
| 5. Checkups | Appointments and monthly checkups, reminders the day before and 2 hours before, next visit booked automatically | – |
| 6. AI reminder calls | Full-screen "incoming call" the day before; assistant speaks in English/Telugu/Hindi (TTS), understands "yes"/"later" (speech recognition), retries, logs every call; server escalates to the caretaker when the patient does not confirm | Firebase for pushes to the caretaker's phone |
| 7. Admin dashboard | Overview, live map, requests, SOS log, ambulance verification, user roles, call outcomes, audit log | – |
| 8. Health records | Private upload (photo/PDF), AI reading of lab values (flags recomputed, not trusted from the AI) and prescriptions → one tap to add reminders | Trend charts |
| 9. Nutrition | Targets from formulas (Mifflin-St Jeor, ICMR protein, WHO salt/sugar, condition rules); 7-day Indian meal plan by AI within those targets, checked and replaced by a built-in plan if off-target; food–medicine cautions | – |
| 10. Medicine identification | On-phone OCR (ML Kit) → fuzzy match in the medicine catalogue; AI reading as fallback (also reads expiry); add to reminders in one tap; dataset importer for the Kaggle Indian medicine dataset | Photograph the dataset and train the classifier on Colab |

Checks: backend 75 automated tests pass; Flutter analyzer clean, 29 tests pass, web build compiles; the SQL parses (104 statements).

**Setup needed before the app runs with real data:** a free Supabase project (run the SQL), Gemini and Groq keys, and Android Studio for APK builds. Later: a free Firebase project for push messages.
