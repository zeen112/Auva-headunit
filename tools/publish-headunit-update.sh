#!/usr/bin/env bash
# Publish the newest head-unit APK to Cloudflare R2 (single object, replaced each release).
# Prereqs: wrangler logged in (npx wrangler login) OR CLOUDFLARE_API_TOKEN + CLOUDFLARE_ACCOUNT_ID set.
# Usage:
#   tools/publish-headunit-update.sh [path-to-apk] [notes]
set -euo pipefail
cd "$(dirname "$0")/.."

APK="${1:-/root/outbox/Auva-headunit-universal.apk}"
NOTES="${2:-Percepat mulai lagu di head unit.}"
BUCKET="${R2_BUCKET:-auva-headunit}"

[ -f "$APK" ] || { echo "APK tidak ditemukan: $APK" >&2; exit 1; }
command -v wrangler >/dev/null 2>&1 || command -v npx >/dev/null 2>&1 || { echo "wrangler/npx tidak ada" >&2; exit 1; }
WRANGLER="$(command -v wrangler || echo 'npx wrangler')"

VERSION_NAME="$(sed -n 's/.*bitchordVersionName"\] = "\([^"]*\)".*/\1/p' build.gradle.kts | head -1)"
VERSION_CODE="$(sed -n 's/.*providers.exec.*//p' build.gradle.kts >/dev/null; git show -s --format=%ct HEAD)"
[ -n "$VERSION_NAME" ] && [ -n "$VERSION_CODE" ] || { echo "versi tidak terbaca" >&2; exit 1; }

SHA="$(sha256sum "$APK" | awk '{print $1}')"
SIZE="$(stat -c%s "$APK")"
echo "== $VERSION_NAME (code $VERSION_CODE)"
echo "== sha256 $SHA  size $SIZE"

$WRANGLER r2 bucket create "$BUCKET" 2>/dev/null || true
$WRANGLER r2 object put "$BUCKET/auva-headunit.apk" --file="$APK" --content-type="application/vnd.android.package-archive"

cat > version.json.tmp <<EOF
{
  "versionName": "$VERSION_NAME",
  "versionCode": $VERSION_CODE,
  "releaseUrl": "https://github.com/zeen112/Auva-headunit",
  "apkUrl": "https://download.auva-web.vercel.app/auva-headunit.apk",
  "apkSha256": "$SHA",
  "apkSize": $SIZE,
  "notes": "$NOTES"
}
EOF
$WRANGLER r2 object put "$BUCKET/version.json" --file=version.json.tmp --content-type="application/json"
mv version.json.tmp version.json

cat <<'NEXT'
Selesai. Pastikan bucket punya public access / custom domain: download.auva-web.vercel.app
- Dashboard Cloudflare -> R2 -> bucket auva-headunit -> Settings -> Custom Domains -> connect download.auva-web.vercel.app
- Lalu purge cache untuk /version.json dan /auva-headunit.apk di domain itu.
Head unit akan membaca version.json baru pada pengecekan berikutnya (per jam).
NEXT
