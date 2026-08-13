# 🛡️ GuardianSync - System State & Technical Specification

## 1. Purpose of This File
*This document is the Single Source of Truth (SSoT) for GuardianSync. Every AI chat assistant MUST read this document before generating or modifying code. Do NOT assume any endpoint, database collection, or Flutter route exists unless explicitly documented here.*

## 2. Core Architecture & Stack
- **Frontend:** Flutter (Dart), Clerk Auth (`clerk_flutter`), Sensor APIs (`sensors_plus`).
- **Backend:** FastAPI (Python), Uvicorn server, PyFireStore, Motor/PyMongo.
- **Databases:** Cloud Firestore (Real-time alert states) & MongoDB Atlas (User profiles & contacts).
- **ML Pipeline:** XGBoost / Scikit-Learn trained on MobiAct features for continuous window anomaly detection.

## 3. Built & Verified Production Modules
*For every item below, document what the code actually does under the hood:*

### A. Frontend Screens (`lib/features/`)
1. **`splash_screen.dart` (Splash / Intro Screen):**
   - **What the code actually does:** Displays branded entry layout with app tagline ("Your Silent Companion. Always Watching. Always Caring.") and a dynamic, multi-colored pulsating dot loader (`AnimatedBuilder` wave animation). Integrated via `SplashScreenWrapper` in `main.dart` with a 2-second cosmetic delay before routing seamlessly into the Clerk Authentication Gate (`/auth`).
2. **`passive_check_screen.dart` (Home Dashboard):**
   - **What the code actually does:** Calculates continuous Signal Magnitude Vector ($SMV = \sqrt{x^2 + y^2 + z^2}$) and window motion standard deviation from mobile accelerometer hardware. Streams telemetry payloads every 10 seconds to `POST /api/logs`. Contains dynamic state listeners that shift the screen layout from "Safe" to "Emergency Distress" upon backend anomaly signal detection. Contains a manual reset button triggering `POST /api/users/{uid}/reset`.
3. **`contacts_screen.dart` (Emergency Contacts Management):**
   - **What the code actually does:** Fetches current trusted circle array from `GET /api/users/{uid}`. Provides a validated UI form (name & phone number checks) to add/remove trusted contacts. Updates the `emergency_contacts` array in Firestore/MongoDB via FastAPI calls with anti-double-tap UI protection.

### B. Backend Routes & State Machine (`FastAPI`)
- `POST /api/logs`: Receives 10-second $SMV$ telemetry, runs inference against the MobiAct XGBoost model, scores anomaly probability, and updates Firestore state (`status`, `buffer_initiated_at`, `escalated_at`).
- `GET /api/users/{uid}`: Fetches user document, health baseline context, and `emergency_contacts` list.
- `POST /api/users`: Upserts profile details and trusted contacts into MongoDB/Firestore.
- `POST /api/users/{uid}/reset`: Resets active alert buffers back to baseline `"Safe"`.

### C. Cloud Firestore Data Schema
- **Active User Document:** `users/{uid}`
- **Tracked Fields:** `uid`, `status` ("Safe" / "Verification Buffer Active" / "Emergency Alert Active"), `buffer_initiated_at`, `escalated_at`, `last_cleared_at`, `emergency_contacts` (array of objects).

## 4. Unbuilt Feature Backlog (Target Implementation Order)
1. **Page 3: Health & Medication Onboarding (`onboarding_screen.dart`):**
   - Capture age, chronic conditions, and initial medicine name/time. Store via `POST /api/users/onboard`.
2. **Page 6: Smart Medication Schedule (`medication_screen.dart`):**
   - Read onboarding medicine array and schedule local device alarms via `flutter_local_notifications`.
3. **Page 7: Code Word Setup & Background Voice Trigger (`code_word_screen.dart`):**
   - Save secret `code_word` on Firestore user doc. Configure on-device voice listener to trigger emergency escalation state on phrase match.
4. **Local Fall Detection Spike Guard:**
   - Instant Flutter-side check ($SMV > 25 \\, m/s^2$) triggering a 5-minute silent countdown before initiating audio alarm and backend escalation.
5. **Page 9: Settings Menu (`settings_screen.dart`):**
   - Menu routes to contacts, code word, and Clerk logout button.

## 5. Guardrail Instructions for AI Assistant
1. Read this file before taking any action.
2. Focus strictly on ONE backlog module per chat.
3. Provide complete, runnable code diffs without modifying existing verified routes.
