#!/bin/bash
# Prüft den Eigenbau gegen das Hersteller-Image: gleiche Datenbank, Anmeldung,
# Zugriffsschutz, Oberfläche und der Weg zurück zum Original.
set -euo pipefail
NEU=${1:?Image fehlt}
ALT=$(sed -n 's/^FROM \(authelia\/authelia[^ ]*\).*/\1/p' Dockerfile)
W=$(mktemp -d); trap 'docker rm -f at >/dev/null 2>&1 || true' EXIT
PW=$(openssl rand -hex 12)
HASH=$(docker run --rm "$ALT" authelia crypto hash generate argon2 --password "$PW" | sed -n 's/^Digest: //p')
cat > "$W/users.yml" <<Y
users:
  test:
    displayname: Test
    password: '$HASH'
    email: test@example.com
Y
cat > "$W/configuration.yml" <<Y
server: { address: 'tcp://0.0.0.0:9091/auth' }
authentication_backend: { file: { path: /config/users.yml } }
access_control:
  default_policy: deny
  rules:
    - { domain: 'eins.example.com', policy: one_factor }
    - { domain: 'zwei.example.com', policy: two_factor }
session:
  secret: '$(openssl rand -hex 32)'
  cookies: [ { domain: example.com, authelia_url: 'https://auth.example.com/auth' } ]
storage: { encryption_key: '$(openssl rand -hex 32)', local: { path: /config/db.sqlite3 } }
notifier: { filesystem: { filename: /config/n.txt } }
identity_validation: { reset_password: { jwt_secret: '$(openssl rand -hex 32)' } }
Y
B=http://127.0.0.1:19091
H=(-H 'X-Forwarded-Proto: https' -H 'X-Forwarded-Host: auth.example.com')
code() { curl -s -o /dev/null -w '%{http_code}' "$@"; }
soll() { [ "$2" = "$3" ] && echo "  ok: $1 ($2)" || { echo "  FEHLER: $1: $2 statt $3"; docker logs at | tail -20; exit 1; }; }
# curl schickt Cookies für example.com nicht an 127.0.0.1, deshalb von Hand.
cookie() { sed -n 's/^[Ss]et-[Cc]ookie: \(authelia_session=[^;]*\).*/\1/p' "$J" | tail -1; }
authz() { code -H "Cookie: $(cookie)" -H 'X-Forwarded-Method: GET' -H 'X-Forwarded-Proto: https' -H "X-Forwarded-Host: $1.example.com" -H 'X-Forwarded-Uri: /' -H 'Accept: application/json' "$B/auth/api/authz/forward-auth"; }
pruefe() {
  echo "== $1"
  docker rm -f at >/dev/null 2>&1 || true
  docker run -d --name at -p 127.0.0.1:19091:9091 -v "$W:/config" "$1" >/dev/null
  for _ in $(seq 30); do [ "$(code $B/auth/api/health)" = 200 ] && break; sleep 1; done
  J=$(mktemp)
  soll "Health" "$(code $B/auth/api/health)" 200
  docker exec at /app/healthcheck.sh && echo "  ok: Healthcheck-Skript"
  soll "Oberfläche" "$(code "${H[@]}" $B/auth/)" 200
  js=$(curl -s "${H[@]}" $B/auth/ | grep -oE 'static/js/[^"]+\.js' | head -1); test -n "$js"
  soll "Skriptdatei" "$(code "${H[@]}" "$B/auth/$js")" 200
  soll "ohne Anmeldung gesperrt" "$(authz eins)" 401
  p() { code -D "$J" "${H[@]}" -H 'Content-Type: application/json' -d "{\"username\":\"test\",\"password\":\"$1\",\"keepMeLoggedIn\":false}" $B/auth/api/firstfactor; }
  soll "falsches Passwort" "$(p falsch)" 401
  soll "richtiges Passwort" "$(p "$PW")" 200
  soll "nach Anmeldung frei" "$(authz eins)" 200
  soll "zweiter Faktor fehlt" "$(authz zwei)" 401
  soll "nicht freigegebene Domain" "$(authz drei)" 403
  docker exec at authelia storage schema-info --config /config/configuration.yml | grep -i 'version'
}
pruefe "$ALT"; pruefe "$NEU"; pruefe "$ALT"
