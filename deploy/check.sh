#!/usr/bin/env bash
# Sirf dekhta hai. Kuch likhta, badalta, install ya restart nahi karta.
# Passwords, .env aur container ke environment nahi padhta.
D=${1:-humdono.equzex.com}
h() { printf '\n== %s\n' "$1"; }
SUDO=; [ "$(id -u)" = 0 ] || { sudo -n true 2>/dev/null && SUDO="sudo -n"; }
h "System";       . /etc/os-release; echo "$PRETTY_NAME, $(uname -m), $(nproc) CPU"; free -m | sed -n 1,3p; df -h / | tail -1
grep -qw avx /proc/cpuinfo && echo "AVX: hai (MongoDB 8 chalega)" || echo "AVX: NAHI (MongoDB 5+ nahi chalega)"
h "Docker";       docker --version; docker compose version
docker ps --format 'table {{.Names}}\t{{.Image}}\t{{.Ports}}\t{{.Status}}'
h "Compose projects"; docker compose ls -a
h "Docker networks";  docker network ls --format '{{.Name}} ({{.Driver}})'
h "Humdono naam pehle se?"; { docker ps -a --format '{{.Names}}'; docker volume ls -q; docker network ls --format '{{.Name}}'; } | grep -i humdono || echo "nahi, saaf hai"
h "Khule port";   $SUDO ss -ltnp 2>/dev/null | awk '{print $4, $6}' | sort -u
h "Nginx (host)"; command -v nginx >/dev/null && { nginx -v 2>&1; systemctl is-active nginx; $SUDO nginx -t 2>&1; ls /etc/nginx/sites-enabled /etc/nginx/conf.d 2>/dev/null; $SUDO nginx -T 2>/dev/null | grep -E '^\s*(server_name|listen|proxy_pass|ssl_certificate |set_real_ip_from|real_ip_header|include)' | sort | uniq -c; } || echo "host par nginx nahi (Docker me ho sakta hai, upar list dekho)"
h "Certbot";      command -v certbot >/dev/null && { certbot --version; $SUDO certbot certificates 2>/dev/null | grep -E 'Name|Domains|Identifiers|Expiry'; systemctl list-timers --no-pager 2>/dev/null | grep -i certbot; } || echo "certbot nahi mila"
h "Domain";       echo "$D -> $(getent ahostsv4 "$D" | awk '{print $1}' | sort -u | tr '\n' ' ')"
