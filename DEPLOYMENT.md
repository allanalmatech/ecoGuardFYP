# Deployment

A single small Linux server (2 vCPU, 4 GB RAM) is enough for the pilot.

```
phones ──┐
         ├─ HTTPS ─> reverse proxy (Caddy) ─┬─> /api, /health  -> FastAPI (uvicorn, port 8000)
portal ──┘                                  └─> everything else -> web/dist (static files)
                                                 FastAPI -> PostgreSQL, media folder
```

## 1. Server

Ubuntu 24.04. Point a domain (for example `ecoguard.example.ug`) at the server.

```bash
sudo apt update && sudo apt install -y postgresql python3-venv caddy
sudo -u postgres psql -c "CREATE USER ecoguard WITH PASSWORD 'choose-a-strong-one';"
sudo -u postgres psql -c "CREATE DATABASE ecoguard OWNER ecoguard;"
```

PostGIS is not required today: the buffer check is done in code so it also runs on the phone. Add
PostGIS when you start doing spatial queries across many rivers.

## 2. Backend

```bash
sudo mkdir -p /srv/ecoguard /var/lib/ecoguard/media && cd /srv/ecoguard
# copy the backend/ folder here
python3 -m venv .venv && .venv/bin/pip install -r requirements.txt
```

`/srv/ecoguard/.env`:

```ini
ECOGUARD_ENV=production
ECOGUARD_SECRET_KEY=<output of: python3 -c "import secrets; print(secrets.token_urlsafe(48))">
ECOGUARD_DATABASE_URL=postgresql+psycopg://ecoguard:choose-a-strong-one@localhost:5432/ecoguard
ECOGUARD_MEDIA_DIR=/var/lib/ecoguard/media
ECOGUARD_CORS_ORIGINS=https://ecoguard.example.ug
ECOGUARD_AI_PROVIDER=anthropic
# The administrator can set or replace this key in Portal > Settings.
ECOGUARD_AI_API_KEY=
ECOGUARD_AI_MODEL=<a current vision-capable model id from your provider>
ECOGUARD_SEED_DEMO=false
```

The server refuses to start in production with the default secret key. Check the model id against
your provider's current documentation before going live; model names change.

`/etc/systemd/system/ecoguard.service`:

```ini
[Unit]
Description=EcoGuard API
After=network.target postgresql.service

[Service]
WorkingDirectory=/srv/ecoguard
EnvironmentFile=/srv/ecoguard/.env
ExecStart=/srv/ecoguard/.venv/bin/uvicorn app.main:app --host 127.0.0.1 --port 8000 --workers 2 --proxy-headers
Restart=always
User=www-data

[Install]
WantedBy=multi-user.target
```

```bash
sudo chown -R www-data /var/lib/ecoguard && sudo systemctl enable --now ecoguard
curl http://127.0.0.1:8000/health
```

A `Dockerfile` is included in `backend/` if you prefer containers.

### First administrator

With demo seeding off there are no accounts. Create one, once:

```bash
cd /srv/ecoguard && sudo -u www-data .venv/bin/python - <<'PY'
from app.db import SessionLocal
from app.models import User
from app.security import hash_password
with SessionLocal() as db:
    db.add(User(name="Your Name", email="you@example.ug", role="admin", password_hash=hash_password("a-long-password")))
    db.commit()
PY
```

Add everyone else from the portal (People and roles).

## 3. Web portal

On your PC:

```bash
cd web
echo VITE_API_URL=https://ecoguard.example.ug > .env
npm install && npm run build
```

Copy `web/dist/` to `/srv/ecoguard-web/` on the server.

`/etc/caddy/Caddyfile` (Caddy obtains the HTTPS certificate by itself):

```
ecoguard.example.ug {
    encode gzip
    @api path /api/* /health /docs /openapi.json
    reverse_proxy @api 127.0.0.1:8000
    root * /srv/ecoguard-web
    file_server
    request_body { max_size 25MB }
}
```

`sudo systemctl reload caddy`

## 4. Mobile app

```bash
cd mobile
flutter build apk --release --split-per-abi --dart-define=API_URL=https://ecoguard.example.ug
```

`--split-per-abi` produces one APK per processor type (about a third the size of a universal APK);
give most phones `app-arm64-v8a-release.apk` and older ones `app-armeabi-v7a-release.apk`.

Before a public release:

1. Create a signing key and reference it from `android/key.properties` (the project still signs
   with the debug key). Keep the key file and passwords out of git and backed up; losing them means
   you can never update the app.
2. Change `applicationId` in `android/app/build.gradle.kts` if you want a cleaner id than
   `com.ecoguard.app.eco_guard_app`. Do it before the first release; it cannot change afterwards.
3. For Google Play, build an app bundle instead: `flutter build appbundle --release --dart-define=API_URL=...`

Android blocks plain `http://` in release builds, so the API must be served over HTTPS.

## 5. After deploying

- Sign in to the portal, open Settings, and replace the provisional river line with your traced one.
- Send a test report from a phone and watch it appear under Cases.
- Settings lets the administrator set the AI provider, model and API key. The key is encrypted in the
  database and is never returned to the portal after saving.

## 6. Backups and upkeep

```bash
# nightly, from cron
pg_dump -U ecoguard ecoguard | gzip > /backup/ecoguard-$(date +%F).sql.gz
rsync -a /var/lib/ecoguard/media/ /backup/media/
```

Evidence files are court material: keep backups off the server, and never edit files in the media
folder (the evidence pack will report any file whose fingerprint has changed).

Audit logs: export a CSV from the portal before using "Delete old logs". Entries from the last 30
days cannot be deleted, and each deletion is itself recorded.

Updating: copy the new `app/` folder, `sudo systemctl restart ecoguard`. Until Alembic migrations
are added (see TODO), a release that changes database tables needs a manual `ALTER TABLE`.

## 7. Push notifications (Firebase Cloud Messaging)

Optional. Without it, messages still reach the app's inbox whenever it syncs.

1. In the Firebase console create a project, then add an **Android app** with the package name
   from `android/app/build.gradle.kts` (`com.ecoguard.app.eco_guard_app` unless you changed it).
   You do not need to download `google-services.json`; the app is configured from the four values below.
2. Project settings > General > Your apps shows the **App ID** and **Web API key**; Project settings
   > Cloud Messaging shows the **Sender ID**; the **Project ID** is at the top of General.
3. Build the app with them:

   ```bash
   flutter build apk --release --split-per-abi \
     --dart-define=API_URL=https://ecoguard.example.ug \
     --dart-define=FIREBASE_API_KEY=... --dart-define=FIREBASE_APP_ID=... \
     --dart-define=FIREBASE_SENDER_ID=... --dart-define=FIREBASE_PROJECT_ID=...
   ```
4. Project settings > Service accounts > Generate new private key. Put the JSON file on the server
   (for example `/srv/ecoguard/firebase.json`, readable only by `www-data`) and add to `.env`:
   `ECOGUARD_FCM_SERVICE_ACCOUNT=/srv/ecoguard/firebase.json`, then restart the service.
5. Send a message from the portal (Messages). Settings > Connections shows "Connected".

If the phone build fails or no token is registered with only the four values, add the standard
`google-services.json` and Gradle plugin as described in the FlutterFire documentation; this route
has not been tried on a device yet.

## 8. Verification codes by SMS and e-mail

Needed in production so people can prove a phone number or e-mail (this is what lets reports they
left with that contact be added to their account) and reset a forgotten password.

SMS, through Africa's Talking (https://africastalking.com), which covers MTN and Airtel Uganda:

```ini
ECOGUARD_SMS_PROVIDER=africastalking
ECOGUARD_AT_USERNAME=<your app username>
ECOGUARD_AT_API_KEY=<api key>
ECOGUARD_AT_SENDER_ID=<approved sender name, or leave empty>
```

E-mail, through any SMTP server:

```ini
ECOGUARD_SMTP_HOST=smtp.example.ug
ECOGUARD_SMTP_PORT=587
ECOGUARD_SMTP_USER=...
ECOGUARD_SMTP_PASSWORD=...
ECOGUARD_SMTP_FROM=EcoGuard <no-reply@example.ug>
```

With neither configured, a production server creates codes but cannot deliver them, so
verification and password reset will not work. A development server (`ECOGUARD_ENV=development`)
returns the code to the app instead, where it appears under the code field for demos.
Each SMS costs money: codes are limited to one per minute per person and five wrong tries.
