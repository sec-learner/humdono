#!/usr/bin/env bash
# Only looks. Writes, changes, installs and restarts nothing.
# Does not read passwords, .env files or container environments.
D=${1:-humdono.equzex.com}
h() { printf '\n== %s\n' "$1"; }
SUDO=; [ "$(id -u)" = 0 ] || { sudo -n true 2>/dev/null && SUDO="sudo -n"; }
h "System";       . /etc/os-release; echo "$PRETTY_NAME, $(uname -m), $(nproc) CPU"; free -m | sed -n 1,3p; df -h / | tail -1
grep -qw avx /proc/cpuinfo && echo "AVX: yes (MongoDB 8 will run)" || echo "AVX: NO (MongoDB 5+ will not run)"
h "Docker";       docker --version; docker compose version
docker ps --format 'table {{.Names}}\t{{.Image}}\t{{.Ports}}\t{{.Status}}'
h "Compose projects"; docker compose ls -a
h "Docker networks";  docker network ls --format '{{.Name}} ({{.Driver}})'
h "Humdono name already used?"; { docker ps -a --format '{{.Names}}'; docker volume ls -q; docker network ls --format '{{.Name}}'; } | grep -i humdono || echo "no, clear"
h "Open ports";   $SUDO ss -ltnp 2>/dev/null | awk '{print $4, $6}' | sort -u
h "Nginx (host)"; command -v nginx >/dev/null && { nginx -v 2>&1; systemctl is-active nginx; $SUDO nginx -t 2>&1; ls /etc/nginx/sites-enabled /etc/nginx/conf.d 2>/dev/null; $SUDO nginx -T 2>/dev/null | grep -E '^\s*(server_name|listen|proxy_pass|ssl_certificate |set_real_ip_from|real_ip_header|include)' | sort | uniq -c; } || echo "no nginx on the host (it may be in Docker, see the list above)"
h "Certbot";      command -v certbot >/dev/null && { certbot --version; $SUDO certbot certificates 2>/dev/null | grep -E 'Name|Domains|Identifiers|Expiry'; systemctl list-timers --no-pager 2>/dev/null | grep -i certbot; } || echo "certbot not found"
h "Domain";       echo "$D -> $(getent ahostsv4 "$D" | awk '{print $1}' | sort -u | tr '\n' ' ')"
