#!/usr/bin/env bash
# Runs Humdono on a server. Touches nothing but its own things.
set -euo pipefail
FILE=$([ -z "${2:-}" ] || readlink -f "$2" || true)
FILE2=$([ -z "${3:-}" ] || readlink -f "$3" || true)
cd "$(dirname "$(readlink -f "$0")")"
die() { echo "STOPPED: $*" >&2; exit 1; }
root() { [ "$(id -u)" = 0 ] || die "run this with sudo"; }
load() { [ -f .env ] || die "run ./humdono.sh up first"; set -a; . ./.env; set +a; }
dc() { docker compose "$@"; }
rand() { od -An -N24 -tx1 /dev/urandom | tr -d ' \n'; }

up() {
  if [ ! -f .env ]; then
    [ -n "${ADMIN_EMAIL:-}" ] || die "the first time, give an email: ADMIN_EMAIL=you@example.com ./humdono.sh up"
    docker volume inspect humdono_mongo-data >/dev/null 2>&1 && die "the database exists but .env does not. Put the old .env back, or the password is lost."
    local port=18180; while ss -ltnH | awk '{print $4}' | grep -q ":$port\$"; do port=$((port + 1)); done
    (umask 077; cat > .env <<X
DOMAIN=${DOMAIN:-humdono.equzex.com}
HUMDONO_PORT=$port
ADMIN_EMAIL=$ADMIN_EMAIL
ADMIN_PASSWORD=$(rand)
MONGO_ROOT_PASSWORD=$(rand)
MONGO_APP_PASSWORD=$(rand)
# Empty = find or request a certificate. To use your own, fill in both paths.
SSL_CERT=
SSL_KEY=
X
    )
    echo "Created $PWD/.env (it holds the passwords, keep it safe)"
  fi
  load
  dc up -d --build --wait --wait-timeout 180
  curl -fsS --noproxy "*" "http://127.0.0.1:$HUMDONO_PORT/healthz"; echo; echo "Running: 127.0.0.1:$HUMDONO_PORT"
}

render() { # $1 = http | https
  cat nginx/http.conf
  [ "$1" = http ] || sed -e "s|__CERT__|$SSL_CERT|; s|__KEY__|$SSL_KEY|; s|__PORT__|$HUMDONO_PORT|" -e '/__CLOUDFLARE__/{
r /dev/stdin
d
}' nginx/https.conf < <(sed 's|.*|    set_real_ip_from &;|' nginx/cloudflare-ips.txt)
}
# A bad config is undone and nginx is not reloaded.
install_conf() {
  local old; old=$(mktemp); [ -f "$CONF" ] && cp "$CONF" "$old"
  render "$1" | sed "s|__DOMAIN__|$DOMAIN|g" > "$CONF"
  if ! nginx -t; then if [ -s "$old" ]; then cp "$old" "$CONF"; else rm -f "$CONF"; fi; rm -f "$old"; die "nginx rejected the config, so it was undone. Your other sites keep running."; fi
  rm -f "$old"; nginx -s reload; sleep 2 # let the old workers finish
}

web() {
  root; load
  command -v nginx >/dev/null || die "no nginx on this host. See deploy/README.md."
  nginx -t 2>/dev/null || die "the current nginx config already has an error (nginx -t). Fix that first."
  CONF=/etc/nginx/conf.d/$DOMAIN.conf
  local all; all=$(nginx -T 2>/dev/null)
  grep -qF "configuration file $CONF:" <<<"$all" || [ ! -e "$CONF" ] || die "$CONF exists but nginx does not read it"
  [ ! -e "$CONF" ] || head -1 "$CONF" | grep -q humdono-managed || die "$CONF was made by someone else, leaving it alone"
  local names; names=$(awk -v me="$CONF:" '/^# configuration file /{f=$4} f!=me && /server_name/' <<<"$all")
  grep -qwF "$DOMAIN" <<<"$names" && die "$DOMAIN is already in another nginx file"
  mkdir -p /var/www/humdono
  if [ -z "$SSL_CERT" ]; then # does a certificate here already cover this domain?
    local c
    for c in /etc/letsencrypt/live/*/fullchain.pem; do
      [ -r "$c" ] && openssl x509 -in "$c" -noout -checkend 86400 >/dev/null || continue
      case "$(openssl x509 -in "$c" -noout -checkhost "$DOMAIN")" in *"does match"*) SSL_CERT=$c SSL_KEY=${c%fullchain.pem}privkey.pem; echo "Using existing certificate: $c"; break ;; esac
    done
  fi
  if [ -z "$SSL_CERT" ]; then
    SSL_CERT=/etc/letsencrypt/live/$DOMAIN/fullchain.pem SSL_KEY=/etc/letsencrypt/live/$DOMAIN/privkey.pem
    if [ ! -f "$SSL_CERT" ]; then
      command -v certbot >/dev/null || die "certbot not found"
      install_conf http
      certbot certonly --webroot -w /var/www/humdono -d "$DOMAIN" --cert-name "$DOMAIN" --non-interactive --agree-tos -m "$ADMIN_EMAIL" --deploy-hook "nginx -s reload" \
        || die "no certificate. In Cloudflare set this one record to 'DNS only' (grey) for a moment, run this again, then switch it back to orange."
    fi
  fi
  [ -r "$SSL_CERT" ] && [ -r "$SSL_KEY" ] || die "certificate file not found: $SSL_CERT"
  install_conf https
  curl -fsSk --noproxy "*" --resolve "$DOMAIN:443:127.0.0.1" "https://$DOMAIN/healthz"; echo; echo "Ready: https://$DOMAIN/admin"
}

web_off() {
  root; load; CONF=/etc/nginx/conf.d/$DOMAIN.conf
  [ -f "$CONF" ] || die "$CONF does not exist"
  head -1 "$CONF" | grep -q humdono-managed || die "$CONF is not ours"
  rm "$CONF"; nginx -t && nginx -s reload; echo "Website off. The database and containers are untouched."
}

backup() {
  load; mkdir -p backups; chmod 700 backups
  local f; f=backups/humdono-$(date +%Y%m%d-%H%M%S).gz
  (umask 077; dc exec -T mongo sh -c 'exec mongodump --quiet --host 127.0.0.1 -u "$MONGO_INITDB_ROOT_USERNAME" -p "$MONGO_INITDB_ROOT_PASSWORD" --authenticationDatabase admin --db humdono --excludeCollection apks --excludeCollection apkparts --archive --gzip' > "$f.part")
  [ -s "$f.part" ] || die "the backup came out empty"
  mv "$f.part" "$f"; echo "$PWD/$f ($(du -h "$f" | cut -f1))"
  ls -1t backups/humdono-*.gz | tail -n +15 | xargs -r rm -- # keep the last 14
}

restore() {
  load; [ -s "${1:-}" ] || die "give a file: ./humdono.sh restore backups/humdono-....gz"
  gzip -t "$1" 2>/dev/null || [ "$(head -c4 "$1" | od -An -tx1 | tr -d ' ')" = 6de29981 ] || die "this does not look like a Humdono backup"
  read -rp "All current Humdono data will be replaced by this backup. Type 'yes': " a; [ "$a" = yes ] || die "nothing changed"
  backup; dc stop app
  dc exec -T mongo sh -c 'exec mongorestore --quiet --host 127.0.0.1 -u "$MONGO_INITDB_ROOT_USERNAME" -p "$MONGO_INITDB_ROOT_PASSWORD" --authenticationDatabase admin --nsInclude "humdono.*" --drop --archive --gzip' < "$1" || { dc start app; die "the restore did not finish. Restore the fresh backup listed above."; }
  # Phones remember the last message number, so the count must never go back.
  dc exec -T mongo sh -c 'exec mongosh --quiet -u "$MONGO_INITDB_ROOT_USERNAME" -p "$MONGO_INITDB_ROOT_PASSWORD" --authenticationDatabase admin humdono --eval "db.counters.updateOne({_id:\"relay\"},{\$inc:{n:1000000}},{upsert:true}).acknowledged"'
  dc start app; echo "Restored."
}

push() { # the two files from the Firebase console, in either order
  load; local f app="" key=""
  for f in "$1" "$2"; do
    [ -s "$f" ] || die "give both files: ./humdono.sh push google-services.json service-account-key.json"
    if grep -q '"service_account"' "$f"; then key=$f; elif grep -q '"mobilesdk_app_id"' "$f"; then app=$f; else die "$f is not one of the two Firebase files"; fi
  done
  [ -n "$app" ] && [ -n "$key" ] || die "both files are of the same kind. One is google-services.json, the other is the service account key."
  local PUSH_APP PUSH_KEY; PUSH_APP=$(base64 -w0 "$app"); PUSH_KEY=$(base64 -w0 "$key"); export PUSH_APP PUSH_KEY
  dc build -q app
  # Tried out first. Nothing is saved until Google accepts it.
  dc run --rm --no-deps -T app node src/push.js || die "nothing was changed. See the line above."
  local t; t=$(umask 077; mktemp ./.env.XXXXXX)
  { grep -vE '^PUSH_(APP|KEY)=' .env; echo "PUSH_APP=$PUSH_APP"; echo "PUSH_KEY=$PUSH_KEY"; } > "$t"; mv "$t" .env
  up
  echo "Push is on. The key is now in $PWD/.env, so you can delete the file $key"
}

push_off() {
  load; local t; t=$(umask 077; mktemp ./.env.XXXXXX)
  grep -vE '^PUSH_(APP|KEY)=' .env > "$t"; mv "$t" .env; unset PUSH_APP PUSH_KEY; up; echo "Push is off."
}

cron() {
  root; local u; u=$(stat -c %U .)
  printf '# humdono-managed\n17 3 * * * %s %s/humdono.sh backup >/dev/null\n' "$u" "$PWD" > /etc/cron.d/humdono
  echo "A backup will run every day at 3:17 (as $u)."
}

case "${1:-}" in
  up|web|backup|cron) "$1" ;;
  web-off) web_off ;;
  push) push "$FILE" "$FILE2" ;;
  push-off) push_off ;;
  restore) restore "$FILE" ;;
  status) load; dc ps; dc logs --tail 20 app ;;
  stop) load; dc stop ;;
  *) echo "Commands: up | web | status | backup | restore FILE | cron | push FILE FILE | push-off | web-off | stop"; exit 1 ;;
esac
