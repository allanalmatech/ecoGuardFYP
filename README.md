# EcoGuard

Community reporting and response tracking for the River Rwizi buffer zone, Mbarara City.

A resident takes one photo. The phone attaches the time and GPS position by itself, checks whether
the spot is inside the protected 100 metres, and sends the report (or keeps it until there is
internet). A vision model screens the photo and scores its confidence. Officers review every report
in a web portal, assign a site visit, record enforcement and print an evidence pack for court.

## What is in this repository

| Folder | What it is | Stack |
|---|---|---|
| `backend/` | The API and all business rules | Python, FastAPI, SQLAlchemy, SQLite (dev) or PostgreSQL (production) |
| `web/` | The officers' and administrators' portal | React, TypeScript, Vite, Leaflet |
| `mobile/` | The app for residents and field officers | Flutter, Riverpod, sqflite (offline first) |
| `tools/` | Language dictionary generator and checker | Python |

Everyone signs in at the same place (`POST /api/v1/auth/login`). The role on the account decides
what they see: residents get the reporting app, officers get the case tools on phone and web.

## Run it on your machine

### 1. Backend

```bash
cd backend
python -m venv .venv && .venv\Scripts\activate      # Windows.  Linux/macOS: source .venv/bin/activate
pip install -r requirements.txt
copy .env.example .env                               # then edit .env
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

Open http://localhost:8000/docs for the interactive API reference. On first start the server
creates the database, a provisional river line, the reward catalogue and (when
`ECOGUARD_SEED_DEMO=true`) the demo accounts and twelve sample cases.

Run the tests with `python -m pytest -q` (15 tests, no network needed).

### 2. Web portal

```bash
cd web
npm install
copy .env.example .env        # VITE_API_URL=http://localhost:8000
npm run dev                   # http://localhost:5173
```

### 3. Mobile app

```bash
cd mobile
flutter pub get
python ../tools/build_dictionaries.py --check        # optional: verify the dictionaries
flutter analyze
flutter test
flutter run --dart-define=API_URL=http://<your-PC-LAN-IP>:8000
```

On the Android emulator the default `http://10.0.2.2:8000` already points at your PC. On a real
phone use your PC's Wi-Fi address and keep both on the same network.

**Important:** the Dart code was written without access to the Flutter SDK, so it has not been
compiled yet. Run `flutter analyze` first and send back any errors. See PROGRESS.md.

## Demo accounts

Password for all: `Demo@1234`. These exist only when demo seeding is on. Never enable it in production.

| Role | Sign in with | Sees |
|---|---|---|
| Community reporter | citizen@ecoguard.demo | Mobile app: report, follow, points |
| Field officer | field@ecoguard.demo | Assigned cases (phone and web), files site findings |
| Review officer | review@ecoguard.demo | Review desk, accepts or rejects reports |
| Supervisor | supervisor@ecoguard.demo | Everything on cases, assigns officers, enforcement, statistics |
| Administrator | admin@ecoguard.demo | All of the above plus people, messages, rewards, sponsors, audit trail, settings |

## How the main ideas work

**Offline first.** A report is written to the phone's database before anything else, with a report
id made on the phone. The sync service uploads the queue when a connection appears. Because the
server treats that id as the key, a retried upload can never create a duplicate case. The app only
says "sent" after the server confirms; until then it says "saved on this phone".

**Anonymous by default.** No account is needed. A reporter can leave a phone number or e-mail
instead, or create an account at the last step. Whatever they choose, officer screens and the
evidence pack never contain who reported. If someone later creates an account with the same phone
number or e-mail, or from the same phone, their earlier reports and the points those reports earned
are attached to it. A report sent from the same phone is attached straight away; one that only
shares a phone number or e-mail is attached after the person confirms a 6-digit code sent to it,
so nobody can claim someone else's reports by typing their number.

**The 100 m buffer.** An administrator traces the river in Google Maps and pastes the points into
Settings > River boundary (GeoJSON import also works). Each report's GPS position is measured
against that line. The setting "line to water mark" accounts for the river's half-width, because
the law measures from the highest water mark, not mid-stream. The phone runs the same maths offline
to tell the reporter; the server's result is the one of record.

**AI screening is advisory.** The photo goes to a hosted vision model (configured in `.env`) which
returns a category, a confidence from 0 to 1, a short description and flags such as "screenshot or
edited". Triage then sorts the queue:

| Triage | When | Meaning for the officer |
|---|---|---|
| AI confident | confidence at least 0.80 and nothing odd | Quick check |
| AI unsure | confidence 0.50 to 0.79, or only a quality flag | Look closely |
| Human review | below 0.50, any blocking flag, AI disagrees with the reporter, AI saw nothing, or AI unavailable | Full manual review |

Thresholds are editable in Settings. An officer accepts or rejects every report; nothing is decided
automatically. With no API key every report simply goes to human review.

**Tamper evidence.** The phone fingerprints (SHA-256) the photo at capture; the server fingerprints
it again on arrival and stores both. The evidence pack re-checks the stored file each time it is
generated. The audit trail is hash-chained, so an edited entry is detectable.

**Rewards.** Points are paid once per milestone (received, accepted, confirmed on site, resolved)
and can be swapped for vouchers or green technology. Administrators approve each request; a
rejected request refunds the points.

**Languages.** All app text lives in XML dictionaries (`mobile/assets/i18n/*.xml`), generated from
`tools/build_dictionaries.py`. English and Kiswahili are complete. Runyankore is a rough draft of
core strings: correct and complete it in `tools/translations/nyn.csv` (a spreadsheet) and rebuild.
Missing keys fall back to English, so a partial translation never breaks the app.

**Sending while closed, and push.** Android WorkManager uploads queued reports when a connection
returns even if the app was closed. Admin messages and case updates are pushed to phones through
Firebase when its keys are supplied (DEPLOYMENT.md); without them they arrive on the next sync.

**Light on the phone.** At start-up the app reads the phone's memory size and picks a tier (low,
mid, high) that sets the image cache budget, photo resolution, thumbnail decode size, inbox length
and whether decorative animation runs. Lists build rows lazily and the bootstrap request uses an
ETag so an unchanged payload costs almost no data.

## Design

Identity: a survey map of a wetland. Deep papyrus green, river-mist surfaces, laterite red (the
colour of local murram) for urgency, sun yellow for rewards. No gradients; depth comes from solid
stacked edges, and every button sinks when pressed. Display type is Bricolage Grotesque; body type
is Atkinson Hyperlegible Next, a typeface designed for low-vision readers. Tokens are shared between
`mobile/lib/core/theme/tokens.dart` and `web/src/styles.css`.

Accessibility built in: 56 dp touch targets, icon plus words everywhere (never colour alone),
screen-reader labels and live regions, system text scaling plus an in-app larger-text switch,
stronger-contrast mode, reduced motion (system and in-app), haptic confirmation, voice notes for
people who prefer speaking to typing, and plain-language errors that say what to do next.

See also: [PROGRESS.md](PROGRESS.md), [TODO.md](TODO.md), [DEPLOYMENT.md](DEPLOYMENT.md).
