# To do

Ordered by what unblocks the pilot soonest.

## 1. First, on your PC

- [ ] `cd mobile && flutter pub get && flutter analyze` and fix anything it reports (code was written without a compiler).
- [ ] `flutter test` (logic and guide tests).
- [ ] Run on a real low-end Android phone: camera, GPS fix, voice note, offline queue, sync on reconnect.
- [ ] Delete `backend/ecoguard.db` once (new columns were added), then restart the server.
- [ ] Put a vision API key in `backend/.env` and send 20 to 30 real Rwizi photos through; note where the model is wrong and tune thresholds in Settings.

## 2. Before showing the officers

- [ ] Trace the real river in Google Maps and paste it into Settings > River boundary. Ask Mr. Ayesiga and Mr. Asasira to validate it, then tick "officers have checked this line".
- [ ] Confirm the cut-off year for protected historical structures (interview notes say before 1992).
- [ ] Runyankore: open `tools/translations/nyn.csv` in Excel, correct my draft and fill the empty rows (include the guide's `bot_kw_` keyword rows with words people really use), then run `python tools/build_dictionaries.py`.
- [ ] Kiswahili: have a native speaker read `mobile/assets/i18n/sw.xml`; export a sheet with `--export sw` to correct it.
- [ ] Create a Firebase project and an Africa's Talking account, then follow DEPLOYMENT.md sections 7 and 8. Test one push and one SMS code on a real phone.
- [ ] Replace the launcher icon with the EcoGuard mark (currently the default Flutter icon).
- [ ] Walk through the app with TalkBack switched on and fix any unlabeled control.

## 3. Features not built yet

- [ ] **Historical structures (FR11).** A register of pre-regulation structures and side-by-side comparison with older satellite imagery.
- [ ] **Live map updates** by WebSocket instead of 30-second polling.
- [ ] E-mail verification needs an SMTP server; until one is set, people who sign up with an e-mail cannot verify it in production.
- [ ] **Offline queue for field findings** (reports already queue; officers' site findings need a connection).
- [ ] **USSD / SMS channel** for feature phones (was in the earlier prototype as a simulator only).
- [ ] **Read aloud** (text to speech) for people who cannot read.
- [ ] Advert images, and scheduled (timed) broadcasts.
- [ ] Multiple organisations (NEMA, city council) with case hand-over between them.

## 4. Engineering hygiene

- [ ] Alembic migrations (the app currently creates tables on start, fine for the pilot, not for upgrades).
- [ ] Move media to object storage (S3-compatible) when volume grows.
- [ ] Rate limiting at the reverse proxy; the in-process limiter resets on restart.
- [ ] Portal: automated UI tests (Playwright).
- [ ] CI pipeline: pytest, `npm run build`, `flutter analyze`, `flutter test`.
- [ ] Data protection: register with the Personal Data Protection Office and write the privacy notice shown in the app (Uganda Data Protection and Privacy Act, 2019).
- [ ] Decide a retention period for evidence and audit logs with the city council.
