#!/usr/bin/env bash
# Humdono ko server par chalane wala script. Sirf humdono ki cheezein chhuta hai.
set -euo pipefail
FILE=$([ -z "${2:-}" ] || readlink -f "$2" || true)
cd "$(dirname "$(readlink -f "$0")")"
die() { echo "RUKA: $*" >&2; exit 1; }
root() { [ "$(id -u)" = 0 ] || die "ise sudo ke saath chalao"; }
load() { [ -f .env ] || die "pehle ./humdono.sh up chalao"; set -a; . ./.env; set +a; }
dc() { docker compose "$@"; }
rand() { od -An -N24 -tx1 /dev/urandom | tr -d ' \n'; }

up() {
  if [ ! -f .env ]; then
    [ -n "${ADMIN_EMAIL:-}" ] || die "pehli baar email do: ADMIN_EMAIL=aap@example.com ./humdono.sh up"
    docker volume inspect humdono_mongo-data >/dev/null 2>&1 && die "database pehle se hai par .env nahi hai. Purani .env wapas rakho, warna password nahi milega."
    local port=18180; while ss -ltnH | awk '{print $4}' | grep -q ":$port\$"; do port=$((port + 1)); done
    (umask 077; cat > .env <<X
DOMAIN=${DOMAIN:-humdono.equzex.com}
HUMDONO_PORT=$port
ADMIN_EMAIL=$ADMIN_EMAIL
ADMIN_PASSWORD=$(rand)
MONGO_ROOT_PASSWORD=$(rand)
MONGO_APP_PASSWORD=$(rand)
# Khaali = certbot se naya certificate. Apna ho to dono raaste likho.
SSL_CERT=
SSL_KEY=
X
    )
    echo "Bana: $PWD/.env (passwords isi me hain, ise sambhal kar rakho)"
  fi
  load
  dc up -d --build --wait --wait-timeout 180
  curl -fsS --noproxy "*" "http://127.0.0.1:$HUMDONO_PORT/healthz"; echo; echo "Chal raha hai: 127.0.0.1:$HUMDONO_PORT"
}

render() { # $1 = http | https
  cat nginx/http.conf
  [ "$1" = http ] || sed -e "s|__CERT__|$SSL_CERT|; s|__KEY__|$SSL_KEY|; s|__PORT__|$HUMDONO_PORT|" -e '/__CLOUDFLARE__/{
r /dev/stdin
d
}' nginx/https.conf < <(sed 's|.*|    set_real_ip_from &;|' nginx/cloudflare-ips.txt)
}
# Nayi config galat nikle to purani wapas aati hai aur nginx reload nahi hota.
install_conf() {
  local old; old=$(mktemp); [ -f "$CONF" ] && cp "$CONF" "$old"
  render "$1" | sed "s|__DOMAIN__|$DOMAIN|g" > "$CONF"
  if ! nginx -t; then if [ -s "$old" ]; then cp "$old" "$CONF"; else rm -f "$CONF"; fi; rm -f "$old"; die "nginx ne config nahi maani, purani wapas rakh di. Baaki sites chalti rahengi."; fi
  rm -f "$old"; nginx -s reload; sleep 2 # purane worker band hone do
}

web() {
  root; load
  command -v nginx >/dev/null || die "host par nginx nahi hai. deploy/README.md me 'Nginx Docker me ho' dekho."
  nginx -t 2>/dev/null || die "nginx ki maujooda config me pehle se galti hai (nginx -t). Pehle wo theek karo."
  CONF=/etc/nginx/conf.d/$DOMAIN.conf
  local all; all=$(nginx -T 2>/dev/null)
  grep -qF "configuration file $CONF:" <<<"$all" || [ ! -e "$CONF" ] || die "$CONF hai par nginx use nahi padhta"
  [ ! -e "$CONF" ] || head -1 "$CONF" | grep -q humdono-managed || die "$CONF kisi aur ne banaya hai, use nahi chhedunga"
  local names; names=$(awk -v me="$CONF:" '/^# configuration file /{f=$4} f!=me && /server_name/' <<<"$all")
  grep -qwF "$DOMAIN" <<<"$names" && die "$DOMAIN kisi aur nginx file me pehle se hai"
  mkdir -p /var/www/humdono
  if [ -z "$SSL_CERT" ]; then # pehle se koi certificate is domain par chalta hai (jaise *.equzex.com)?
    local c
    for c in /etc/letsencrypt/live/*/fullchain.pem; do
      [ -r "$c" ] && openssl x509 -in "$c" -noout -checkend 86400 >/dev/null || continue
      case "$(openssl x509 -in "$c" -noout -checkhost "$DOMAIN")" in *"does match"*) SSL_CERT=$c SSL_KEY=${c%fullchain.pem}privkey.pem; echo "Maujooda certificate: $c"; break ;; esac
    done
  fi
  if [ -z "$SSL_CERT" ]; then
    SSL_CERT=/etc/letsencrypt/live/$DOMAIN/fullchain.pem SSL_KEY=/etc/letsencrypt/live/$DOMAIN/privkey.pem
    if [ ! -f "$SSL_CERT" ]; then
      command -v certbot >/dev/null || die "certbot nahi mila"
      install_conf http
      certbot certonly --webroot -w /var/www/humdono -d "$DOMAIN" --cert-name "$DOMAIN" --non-interactive --agree-tos -m "$ADMIN_EMAIL" --deploy-hook "nginx -s reload" \
        || die "certificate nahi mila. Cloudflare me is ek record ko thodi der 'DNS only' (grey) karo, phir dobara chalao. Baad me wapas orange."
    fi
  fi
  [ -r "$SSL_CERT" ] && [ -r "$SSL_KEY" ] || die "certificate file nahi mili: $SSL_CERT"
  install_conf https
  curl -fsSk --noproxy "*" --resolve "$DOMAIN:443:127.0.0.1" "https://$DOMAIN/healthz"; echo; echo "Taiyaar: https://$DOMAIN/admin"
}

web_off() {
  root; load; CONF=/etc/nginx/conf.d/$DOMAIN.conf
  [ -f "$CONF" ] || die "$CONF hai hi nahi"
  head -1 "$CONF" | grep -q humdono-managed || die "$CONF hamari nahi hai"
  rm "$CONF"; nginx -t && nginx -s reload; echo "Website band. Database aur container waise hi hain."
}

backup() {
  load; mkdir -p backups; chmod 700 backups
  local f; f=backups/humdono-$(date +%Y%m%d-%H%M%S).gz
  (umask 077; dc exec -T mongo sh -c 'exec mongodump --quiet --host 127.0.0.1 -u "$MONGO_INITDB_ROOT_USERNAME" -p "$MONGO_INITDB_ROOT_PASSWORD" --authenticationDatabase admin --db humdono --archive --gzip' > "$f.part")
  [ -s "$f.part" ] || die "backup khaali nikla"
  mv "$f.part" "$f"; echo "$PWD/$f ($(du -h "$f" | cut -f1))"
  ls -1t backups/humdono-*.gz | tail -n +15 | xargs -r rm -- # aakhri 14 rakho
}

restore() {
  load; [ -s "${1:-}" ] || die "file do: ./humdono.sh restore backups/humdono-....gz"
  gzip -t "$1" 2>/dev/null || [ "$(head -c4 "$1" | od -An -tx1 | tr -d ' ')" = 6de29981 ] || die "ye Humdono backup nahi lagta"
  read -rp "Abhi ka saara Humdono data is backup se badal jayega. 'haan' likho: " a; [ "$a" = haan ] || die "kuch nahi badla"
  backup; dc stop app
  dc exec -T mongo sh -c 'exec mongorestore --quiet --host 127.0.0.1 -u "$MONGO_INITDB_ROOT_USERNAME" -p "$MONGO_INITDB_ROOT_PASSWORD" --authenticationDatabase admin --nsInclude "humdono.*" --drop --archive --gzip' < "$1" || { dc start app; die "restore poora nahi hua. Upar wala taaza backup restore karo."; }
  # Phones aakhri message ka number yaad rakhte hain, isliye ginti peeche nahi jaani chahiye.
  dc exec -T mongo sh -c 'exec mongosh --quiet -u "$MONGO_INITDB_ROOT_USERNAME" -p "$MONGO_INITDB_ROOT_PASSWORD" --authenticationDatabase admin humdono --eval "db.counters.updateOne({_id:\"relay\"},{\$inc:{n:1000000}},{upsert:true}).acknowledged"'
  dc start app; echo "Wapas aa gaya."
}

cron() {
  root; local u; u=$(stat -c %U .)
  printf '# humdono-managed\n17 3 * * * %s %s/humdono.sh backup >/dev/null\n' "$u" "$PWD" > /etc/cron.d/humdono
  echo "Roz 3:17 par backup hoga ($u ke naam se)."
}

case "${1:-}" in
  up|web|backup|cron) "$1" ;;
  web-off) web_off ;;
  restore) restore "$FILE" ;;
  status) load; dc ps; dc logs --tail 20 app ;;
  stop) load; dc stop ;;
  *) echo "Kaam: up | web | status | backup | restore FILE | cron | web-off | stop"; exit 1 ;;
esac
