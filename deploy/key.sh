#!/usr/bin/env bash
# The permanent key that signs the app. Never prints a secret.
#   ./key.sh new   make the key in ~/humdono-key
#   ./key.sh on    tell the server to accept only apps signed with it
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
DIR=${KEY_DIR:-$HOME/humdono-key}; KEY=$DIR/humdono.jks
die() { echo "STOPPED: $*" >&2; exit 1; }
tool() { docker run --rm --network none --user "$(id -u):$(id -g)" -v "$DIR:/k" -e PASS eclipse-temurin:21-jre-alpine keytool "$@"; }
print() { PASS=$(cat "$DIR/password.txt") tool -list -v -keystore /k/humdono.jks -storepass:env PASS -alias humdono 2>/dev/null | sed -n 's/.*SHA256: *//p' | head -1; }

new() {
  [ ! -e "$DIR" ] || die "$DIR already exists. An app can never change its key, so it is left as it is."
  docker pull -q eclipse-temurin:21-jre-alpine >/dev/null || die "could not download the Java image"
  umask 077; mkdir -p "$DIR"
  od -An -N24 -tx1 /dev/urandom | tr -d ' \n' > "$DIR/password.txt"
  PASS=$(cat "$DIR/password.txt") tool -genkeypair -keystore /k/humdono.jks -storetype PKCS12 -storepass:env PASS -alias humdono -keyalg RSA -keysize 4096 -validity 10950 -dname "CN=Humdono" 2>/dev/null || { rm -rf "$DIR"; die "the key could not be made"; }
  base64 -w0 "$KEY" > "$DIR/key-for-github.txt"
  local p; p=$(print); [ -n "$p" ] || die "the key could not be read back"
  echo "$p" > "$DIR/fingerprint.txt"
  echo "Done. In $DIR: humdono.jks, password.txt, key-for-github.txt"
  echo "Copy that folder to two safe places. Without it the app can never be updated."
}

on() {
  [ -f .env ] || die "run ./humdono.sh up first"
  [ -s "$DIR/fingerprint.txt" ] || die "make the key first: ./key.sh new"
  local p t; p=$(cat "$DIR/fingerprint.txt"); [[ $p =~ ^([0-9A-F]{2}:){31}[0-9A-F]{2}$ ]] || die "$DIR/fingerprint.txt is damaged"
  t=$(umask 077; mktemp ./.env.XXXXXX); { grep -v '^ANDROID_CERT=' .env; echo "ANDROID_CERT=$p"; } > "$t"; mv "$t" .env
  unset ANDROID_CERT; ./humdono.sh up
  echo "The server now accepts only apps signed with your key."
}

case "${1:-}" in new|on) "$1" ;; *) echo "Commands: new | on"; exit 1 ;; esac
