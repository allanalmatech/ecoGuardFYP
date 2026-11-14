# Progress

Last updated: 14 November 2026

## Where things stand

| Part | State | How it was checked |
|---|---|---|
| Backend API | Built and working | 15 automated tests pass (`python -m pytest -q`) |
| Web portal | Built and working | Type-check and production build pass; every page opened in headless Chrome against the live API |
| Mobile app | Written, **not yet compiled** | Flutter SDK could not be installed in the build environment. Code was reviewed by hand; dictionary keys and the guide's matching logic were verified by script. First job on your PC: `flutter pub get`, `flutter analyze`, `flutter test` |

## Second round (14 Nov 2026): the four gaps from the first build

| Item | State | Notes |
|---|---|---|
| Device push notifications | Built. Server side tested against a mock Firebase; phone side uncompiled | Off until you create a Firebase project and supply its keys (DEPLOYMENT.md section 7). Every inbox message is pushed automatically; nothing else changes when push is off |
| Background upload | Built, uncompiled | Uses Android WorkManager: a queued report uploads when a connection returns even if the app was closed, plus a sweep every 6 hours |
| SMS / e-mail verification | Built and tested (server); phone side uncompiled | A 6-digit code proves the number. Reports left with a phone number or e-mail are attached to an account only after that. Reports sent from the same phone are still attached at once. Needs an Africa's Talking account (SMS) or SMTP server (e-mail) in production; on a development server the code is shown in the app |
| Password reset | Built and tested (server) | Same code mechanism, "Forgot password?" on the sign-in sheet |
| Kiswahili | Complete (304 of 304 strings) | Written without a native speaker; needs a read-through |
| Runyankore | Rough draft, 65 of 304 strings | I am not reliable in Runyankore. Correct and complete it in `tools/translations/nyn.csv` (opens in Excel), then run `python tools/build_dictionaries.py` |

**Database change:** this round added columns. Delete your local `backend/ecoguard.db` before starting the server again (it is recreated with demo data).

## Decisions taken (14 Nov 2026)

1. Keep Flutter for mobile (matches the proposal and the previous code base).
2. Build the real FastAPI backend now instead of mock data on the phone.
3. Use a hosted vision model for photo screening, behind a `VisionClassifier` interface so a
   self-trained model can replace it later.
4. Give authorities a separate React web portal on the same API and sign-in.
5. Collapse the seven earlier roles into five (reporter, field officer, review officer, supervisor,
   administrator). Agency, system and super administrator were merged into one administrator role
   because the pilot has a single organisation. The permission matrix is in `backend/app/rbac.py`.
6. The previous Flutter code (mock `AppStore`, 12,000 lines) was replaced, not patched: its state
   lived entirely on one phone, which cannot support sync, a portal or audit. The Android project,
   package id and build setup were kept.

## Requirements from the officers' interviews

| ID | Requirement | State |
|---|---|---|
| FR1 | Photo with GPS on | Done (mobile) |
| FR2 | Automatic date, time, coordinates | Done |
| FR3 | AI identifies the type of encroachment | Done (needs an API key to run live) |
| FR4 | Check against the 100 m buffer | Done (server and phone) |
| FR5 | Anonymous reporting, phone optional | Done |
| FR6 | New cases on a map in real time | Done (portal polls every 30 s; see TODO for push) |
| FR7 | Verify, assign, update status | Done |
| FR8 | Store reports and evidence | Done |
| FR9 | Statistics per month, location, activity | Done |
| FR10 | Notify reporters of progress | Done (in-app inbox, plus device push once Firebase keys are supplied) |
| FR11 | Tell historical from new structures | Partial: officers can mark a structure historical or new; imagery comparison not built |
| FR12 | Record enforcement actions | Done |
| FR13 | Evidence pack for court | Done (printable, with file fingerprints and handling record) |
| FR14 | Reward whistleblowers | Done (points, wallet, catalogue, approval) |

## What you asked for in this round

| Request | State | Where |
|---|---|---|
| One-tap report: photo first, details optional | Done | `mobile/lib/features/report/` |
| Location captured silently, only asked to switch on | Done | `report_flow.dart`, `location_service.dart` |
| Optional voice note and description | Done | `voice_note.dart` |
| AI classification with confidence, portal display, human review of flagged reports | Done | `backend/app/services/ai.py`, `triage.py`; portal Cases page |
| RBAC, single entry point | Done | `backend/app/rbac.py`, `/auth/login` |
| Authority web dashboard | Done | `web/` (Overview, Cases, Trends, Messages, Rewards, Sponsors, People, Audit, Settings) |
| Report categories beyond construction | Done | 8 categories, shared by AI, portal and app |
| Points wallet, vouchers and green technology | Done | Wallet screen; portal Rewards |
| Messages and news from admin | Done: inbox synced to the phone, plus device push when Firebase is configured | Portal Messages; app News tab; `push_service.dart` |
| Guide chatbot | Done, offline, keyword-based | `mobile/lib/features/assistant/` |
| XML dictionary for switching language | Done | `mobile/assets/i18n/`, `tools/build_dictionaries.py` |
| Offline first with later sync | Done | `reports_controller.dart`, `sync_service.dart` |
| Optional sign-up at the end of the flow; anonymous allowed | Done | Send step and Sent screen |
| Contact-only reports linked to a later account | Done | `claim_reports` in `backend/app/routers/auth.py` |
| Sponsored adverts from the admin panel | Done | Portal Sponsors; one labelled card in app |
| Light on low-end phones, cache by device | Done | `device_profile.dart` |
| First-run tutorial | Done | `coach_marks.dart`, replay in Settings |
| Splash screen, lazy loading | Done | `splash_screen.dart`; lazy lists, thumbnails, tabs |
| Accessibility and inclusion | Done (see README), screen-reader pass on a device still needed |
| Logs and audit trail, admin can delete old logs | Done | `backend/app/audit.py`; portal Audit trail |
| 100 m buffer from Google Maps coordinates | Done | Portal Settings > River boundary |
| README, PROGRESS, TODO, DEPLOYMENT | Done | repo root |

## Known gaps (also in TODO.md)

- Mobile code is uncompiled. Expect a handful of analyzer errors to fix on first run.
- Push, background upload and the verification screens are part of that uncompiled code, and push
  has never been tried against a real Firebase project.
- Runyankore translation is a rough draft of 65 strings.
- The river line in the seed data is an approximate trace for development, not a validated boundary.
- SMS delivery through Africa's Talking is written to their documented API but has not been sent live.
