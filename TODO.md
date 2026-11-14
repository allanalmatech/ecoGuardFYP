# To do

Everything known to be missing, partial or unverified, as of 14 November 2026.
Checked against the officers' requirements report, the concept note and the code itself.

Sections A and B block the pilot. Everything after them is ordered by what the pilot needs soonest.

---

## A. Blockers: do these first

- [ ] **Compile the mobile app.** The Dart was written without a Flutter SDK and has never been
      compiled. `cd mobile && flutter pub get && flutter analyze && flutter test`, then fix what it
      reports. Nothing else on the phone can be trusted until this passes.
- [ ] **Delete `backend/ecoguard.db` once.** The verification work added columns and there are no
      migrations yet, so an old database file will fail. It is recreated with demo data on start.
- [ ] **Add a vision API key** to `backend/.env` (`ECOGUARD_AI_API_KEY`). Without it every report
      goes to human review and the AI screening is never exercised.
- [ ] **Trace the real river** in Google Maps and paste it into the portal, Settings, River boundary.
      The seeded line is my rough approximation, not a boundary. Buffer results are indicative
      until officers validate it and the "officers have checked this line" box is ticked.

## B. Built but never run against the real thing

Not missing code. Missing proof. Each needs one real-world test.

- [ ] **AI photo screening** against real Rwizi photographs. Confidence thresholds in Settings were
      chosen by judgement, not measured. Send 20 to 30 real photos through and tune.
- [ ] **Push notifications.** The server sender was tested only against a mock Firebase. The phone
      side is uncompiled, and the four-key `--dart-define` configuration has never produced a token
      on a device. If no token registers, fall back to the standard `google-services.json` setup
      (DEPLOYMENT.md section 7).
- [ ] **SMS verification codes.** Written to the documented Africa's Talking API; no message has
      ever been sent. Needs an account, and a test to a real MTN and a real Airtel number.
- [ ] **E-mail verification codes.** Needs an SMTP server; never sent.
- [ ] **Background upload** (Android WorkManager): never run on a device. Test by queueing a report
      with data off, force-closing the app, then turning data on.
- [ ] **Camera, GPS and voice note on a real low-end phone**, including a cold GPS fix outdoors.
- [ ] **Offline queue end to end** on a real phone with no signal, then reconnecting.
- [ ] **Screen reader pass** with TalkBack on, on every screen, fixing any unlabelled control.
- [ ] **Deployment** from DEPLOYMENT.md on a real server. The document was written, not executed.

## C. Officers' requirements not fully met

- [ ] **FR11, historical versus new structures.** Only half built: an officer can mark a structure
      "existed before the regulations" or "new", and that is stored and shown. Missing: a register
      of pre-regulation structures, and side-by-side comparison with older satellite imagery, which
      is what the officers actually asked for. Also still unanswered: the cut-off year (the
      interview notes suggest before 1992) needs confirming with the city environment office.
- [ ] **FR6, "real time".** The portal polls every 30 seconds rather than receiving a live push.
      Fine for a pilot, but it is not real time. Needs a WebSocket channel.
- [ ] **Non-functional: availability 24/7.** No monitoring, no uptime alerting, no automatic restart
      beyond systemd, no status page. Nobody is told if the server stops.
- [ ] **Non-functional: scalability to other rivers and wetlands.** The data model holds one active
      boundary and one organisation. Multiple rivers, districts or agencies are not supported.
- [ ] **Constraint: reporters with no smartphone or internet.** No channel for feature phones. A
      USSD or SMS reporting path was in the original pitch and does not exist in any form.

## D. Reporter app: missing features

- [ ] **Reply to an officer's question.** An officer can send "request more information" and the
      reporter sees it, but there is no way to answer. The thread is one-way.
- [ ] **Add evidence to an existing report** (a second photo later, or the structure's progress).
- [ ] **Withdraw or correct a sent report.**
- [ ] **A map for the reporter.** They never see their report's position, the river line, or other
      reports nearby. Deliberate for simplicity, but worth revisiting.
- [ ] **Choose an existing photo.** Camera only, on purpose, so photographs cannot be recycled from
      the internet. It also means a photo taken before installing the app cannot be reported.
- [ ] **Video or multiple photos** per report.
- [ ] **Read aloud** (text to speech) for people who cannot read, in all three languages.
- [ ] **Offline map tiles** for field officers working out of signal.
- [ ] **Officers' site findings offline.** Reports queue offline; an officer's site finding still
      needs a connection.
- [ ] **Duplicate detection.** Two residents reporting the same site create two unrelated cases.
      No clustering by location and time.
- [ ] **In-app privacy notice and consent screen**, and an About screen with version and contacts.
- [ ] **Update prompt** when a newer app version is published.
- [ ] **Delete my account and download my data**, both required by the Data Protection Act.
- [ ] **Launcher icon.** Still the default Flutter icon; the EcoGuard mark exists but has not been
      generated into Android icon sizes.

## E. Officer portal and phone case tools: missing

- [ ] **Export cases** to CSV or Excel. Only the audit trail can be exported today.
- [ ] **Pagination in the case list.** The API supports it; the portal shows the first 100 and stops.
- [ ] **Assignment by zone or proximity.** An officer is chosen by hand from a list showing open
      case counts.
- [ ] **Deadlines and escalation.** No timer on a case, no reminder, no overdue list, no escalation
      to a supervisor.
- [ ] **Officer workload and performance view** (cases per officer, time to decision per officer).
- [ ] **Bulk actions** (reject several spam reports at once).
- [ ] **A proper PDF evidence pack.** Today it is a printable page the officer saves as PDF from the
      browser; it is not generated or signed server-side.
- [ ] **Officer notes thread** on a case, separate from the formal timeline.
- [ ] **E-mail or SMS alerts to officers** for urgent cases. Only in-app and push.
- [ ] **Map clustering** when many reports fall in one area, and a heat map layer.
- [ ] **Date-range filter** on statistics. Fixed to all time and last 12 months.

## F. Administration: missing

- [ ] **Edit the report categories** from the portal. They are defined in code in three places
      (`backend/app/services/ai.py`, `mobile/lib/domain/categories.dart`, `web/src/domain.ts`).
- [ ] **Scheduled broadcasts.** A message sends immediately; it cannot be timed.
- [ ] **Advert images.** Sponsored cards are text and a link only.
- [ ] **Advert targeting** by area or language, and a sponsor-facing report.
- [ ] **Points expiry**, and any protection against someone farming points with low-value reports
      beyond the officer's accept or reject decision.
- [ ] **Partner-side voucher checking.** A redemption shows the reporter a code; nothing lets the
      supermarket or supplier verify or mark it used.
- [ ] **Recognition as distinct from rewards** (FR14 mentions both): no leaderboard, badges or
      public thanks for consistent reporters.
- [ ] **Reward stock alerts** when something runs low.

## G. Accounts and security: missing

- [ ] **Sign out of other devices.** Refresh tokens cannot be revoked; a stolen token stays valid
      for 30 days.
- [ ] **Account lockout** after repeated failed sign-ins. Failures are logged, not limited.
- [ ] **Password rules** beyond a 6-character minimum for residents and 8 for staff. No check
      against common passwords.
- [ ] **Two-factor authentication for staff**, who can see every report and every reporter contact.
- [ ] **Rate limiting that survives a restart.** The anonymous-report limiter is in process memory,
      per worker, and resets on restart. It belongs at the reverse proxy.
- [ ] **EXIF stripping decision.** Stored evidence keeps its original EXIF, which can include the
      camera model and GPS. Good for court, but it travels with any copy of the file. Decide and
      document whether to strip it on export.
- [ ] **Face blurring.** The AI flags "faces visible"; nothing blurs them, and officers see the
      original.
- [ ] **Secret rotation.** Changing `ECOGUARD_SECRET_KEY` signs everyone out and invalidates
      pending verification codes. No key rotation support.

## H. Data protection and legal: missing

- [ ] **Register with Uganda's Personal Data Protection Office** and appoint a data controller
      contact (Data Protection and Privacy Act, 2019).
- [ ] **Write the privacy notice** and show it in the app and portal.
- [ ] **Agree a retention period** for evidence, reporter contacts and audit logs with the city
      council, then implement automatic deletion. Only manual audit purging exists.
- [ ] **Data processing agreement** with the AI provider, since photographs leave the country for
      screening. Consider whether that is acceptable to the council, and whether a local or
      self-hosted model is needed instead.
- [ ] **Chain-of-custody procedure** on paper, to accompany the evidence pack in court.

## I. Platform coverage: missing

- [ ] **iOS.** Android only; there is no `ios/` folder.
- [ ] **A web version for reporters**, for anyone who will not install an app.
- [ ] **Tablet layouts** for the mobile app. It is built for phones.
- [ ] **Portal in other languages.** English only; the XML dictionaries cover the phone app alone.
- [ ] **Crash and error reporting** (Sentry or similar) in all three parts. No idea today when
      something fails on a user's phone.

## J. Engineering and operations: missing

- [ ] **Database migrations.** Tables are created on start-up. Any future schema change needs manual
      SQL. Add Alembic before the first real deployment with real data.
- [ ] **Object storage for evidence** (S3-compatible). Files sit on the server disk.
- [ ] **Automated backups** actually scheduled and restored once as a test. DEPLOYMENT.md gives the
      commands; nothing runs them.
- [ ] **CI pipeline**: pytest, `npm run build`, `flutter analyze`, `flutter test` on every push.
- [ ] **Portal UI tests** (Playwright). None exist.
- [ ] **Flutter widget tests.** Only logic and guide tests exist.
- [ ] **Load test.** Never run. Unknown behaviour with hundreds of reports arriving at once.
- [ ] **Health and metrics endpoint** beyond `/health`, for monitoring.
- [ ] **Log rotation and structured logs** on the server.
- [ ] **A staging environment** separate from production.

## K. Product and sustainability: missing

- [ ] **Subscription and billing.** The officers supported a monthly local-government subscription,
      and the proposal rests on it. Nothing in the system tracks a subscription, an invoice or a
      payment.
- [ ] **Multi-organisation support** with case hand-over between NEMA and the city council.
- [ ] **A user manual and training material** for officers and for community mobilisers.
- [ ] **Pilot measurement plan**: what counts as success for the 3 river sections, 500 users and 200
      verified reports in the pitch, and how it is measured from the data the system holds.

## L. Translations

- [ ] **Runyankore is a rough draft**, 65 of 304 strings, written without a native speaker. Correct
      and complete it in `tools/translations/nyn.csv` (opens in Excel), including the guide's
      `bot_kw_` keyword rows, which need the words people really use. Then run
      `python tools/build_dictionaries.py`.
- [ ] **Kiswahili is complete but unreviewed**, 304 of 304 strings, also written without a native
      speaker. Export a sheet with `--export sw` for someone to correct.
- [ ] **No Luganda**, which some Mbarara residents use.
- [ ] **The guide chatbot's keyword lists** are only as good as their language. Runyankore has none
      yet, so the guide answers in English for Runyankore users.
