#!/usr/bin/env bash
set -Eeuo pipefail

APP_ROOT=/srv/ecoguard
REPO="$APP_ROOT/repo"
BACKEND="$APP_ROOT/backend"
WEB_ROOT=/srv/ecoguard-web
RELEASES=/var/lib/ecoguard/releases
STATUS=/var/lib/ecoguard/update-status.json
API_URL=https://ecoguard.asutdev.site

write_status() {
  local state="$1" message="$2" commit="${3:-}"
  jq -n --arg status "$state" --arg message "$message" --arg commit "$commit" \
    --arg at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    '{status:$status,message:$message,commit:$commit,updated_at:$at}' > "$STATUS.tmp"
  mv "$STATUS.tmp" "$STATUS"
}

finish_error() {
  write_status failed "Update failed. Check the server journal for details." "$(git -C "$REPO" rev-parse --short HEAD 2>/dev/null || true)"
}
trap finish_error ERR

write_status running "Fetching the latest approved Git commit."
git -C "$REPO" fetch --prune origin
git -C "$REPO" checkout main
git -C "$REPO" pull --ff-only origin main
commit=$(git -C "$REPO" rev-parse --short HEAD)

write_status running "Installing backend dependencies." "$commit"
"$APP_ROOT/venv/bin/pip" install --quiet -r "$REPO/backend/requirements.txt"
rsync -a --delete "$REPO/backend/app/" "$BACKEND/app/"

write_status running "Building the portal." "$commit"
npm ci --prefix "$REPO/web" --silent
VITE_API_URL="$API_URL" npm run build --prefix "$REPO/web" --silent
rsync -a --delete "$REPO/web/dist/" "$WEB_ROOT/"

if command -v flutter >/dev/null 2>&1; then
  write_status running "Building the Android release." "$commit"
  (cd "$REPO/mobile" && flutter pub get --suppress-analytics && flutter build apk --release --dart-define=API_URL="$API_URL")
  cp "$REPO/mobile/build/app/outputs/flutter-apk/app-release.apk" "$RELEASES/ecoguard-latest.apk"
  version=$(sed -n 's/^version: //p' "$REPO/mobile/pubspec.yaml" | tr -d '\r' | head -n 1)
  sha256=$(sha256sum "$RELEASES/ecoguard-latest.apk" | awk '{print $1}')
  jq -n --arg version "$version" --arg url "/downloads/ecoguard-latest.apk" --arg sha256 "$sha256" \
    --arg commit "$commit" --arg published_at "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
    '{version:$version,url:$url,sha256:$sha256,commit:$commit,published_at:$published_at}' > "$RELEASES/latest.json.tmp"
  mv "$RELEASES/latest.json.tmp" "$RELEASES/latest.json"
fi

write_status running "Restarting the API." "$commit"
sudo -n systemctl restart ecoguard
write_status success "Application updated successfully." "$commit"
