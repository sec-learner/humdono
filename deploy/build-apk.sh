#!/usr/bin/env bash
# Run by .github/workflows/apk.yml. Reads the key from KEYSTORE (base64) and
# KEYSTORE_PASSWORD, and leaves the signed app in out/.
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")/.."
die() { echo "::error::$*"; exit 1; }
KEYSTORE_PASSWORD=$(tr -d '[:space:]' <<<"${KEYSTORE_PASSWORD:-}")
[ -n "${KEYSTORE:-}" ] && [ -n "$KEYSTORE_PASSWORD" ] || die "Add the secrets KEYSTORE and KEYSTORE_PASSWORD first (Settings > Secrets and variables > Actions)."
umask 077; jks=${RUNNER_TEMP:-$(mktemp -d)}/humdono.jks
tr -d '[:space:]' <<<"$KEYSTORE" | base64 -d > "$jks" 2>/dev/null || die "KEYSTORE is not complete. Copy all of key-for-github.txt again."
export KEYSTORE_PASSWORD
keytool -list -keystore "$jks" -storepass:env KEYSTORE_PASSWORD -alias humdono >/dev/null 2>&1 || die "KEYSTORE and KEYSTORE_PASSWORD do not fit together. Copy both files again."
printf 'storeFile=%s\nstorePassword=%s\nkeyAlias=humdono\nkeyPassword=%s\n' "$jks" "$KEYSTORE_PASSWORD" "$KEYSTORE_PASSWORD" > app/android/key.properties
umask 022
(cd app && flutter build apk --release --target-platform android-arm64,android-arm --dart-define=SERVER_URL=https://humdono.equzex.com)
version=$(sed -n 's/^version: *\([0-9.]*\)+.*/\1/p' app/pubspec.yaml); mkdir -p out
cp app/build/app/outputs/flutter-apk/app-release.apk "out/humdono-$version.apk"
signer=$(ls -d "$ANDROID_HOME"/build-tools/*/apksigner | sort -V | tail -1)
print=$("$signer" verify --print-certs "out/humdono-$version.apk" 2>/dev/null | sed -n 's/.*certificate SHA-256 digest: //p' | head -1)
want=$(keytool -list -v -keystore "$jks" -storepass:env KEYSTORE_PASSWORD -alias humdono 2>/dev/null | sed -n 's/.*SHA256: *//p' | head -1 | tr -d : | tr A-F a-f)
[ -n "$print" ] && [ "$print" = "$want" ] || die "The app was not signed with your key."
echo "humdono-$version.apk is signed with your key: $(sed 's/../&:/g; s/:$//' <<<"$print" | tr a-f A-F)" | tee -a "${GITHUB_STEP_SUMMARY:-/dev/null}"
