#!/usr/bin/env bash
# Checks a live Laravel site from the outside. It only reads pages and changes nothing.
# Usage: ./check.sh https://example.com
set -u

url=${1:-}
case $url in
  http://?* | https://?*) url=${url%/} ;;
  *) echo "Usage: ./check.sh https://example.com" >&2; exit 2 ;;
esac

failed=0
pass() { echo "ok    $1"; }
fail() { echo "FAIL  $1"; failed=1; }
get() { curl -sS --max-time 15 "$@" 2>/dev/null; }

# $1: what is checked, $2: path, $3: text that gives the problem away
must_not_show() {
  if get "$url$2" | grep -aqiE "$3"; then fail "$1 is open to everyone: $url$2"; else pass "$1 is not public"; fi
}

if ! get -o /dev/null "$url"; then
  echo "FAIL  $url cannot be reached" >&2
  exit 1
fi

host=${url#*://}
host=${host%%/*}

if [[ $url == https://* ]]; then
  if [[ $(get -o /dev/null -w '%{redirect_url}' "http://$host/") == https://* ]]; then
    pass "HTTP redirects to HTTPS"
  else
    fail "HTTP does not redirect to HTTPS"
  fi
  port=443
  [[ $host == *:* ]] && port=${host##*:}
  if openssl s_client -connect "${host%%:*}:$port" -servername "${host%%:*}" </dev/null 2>/dev/null | openssl x509 -noout -checkend 1209600 >/dev/null 2>&1; then
    pass "The certificate is valid for 14 more days"
  else
    fail "The certificate ends within 14 days"
  fi
else
  fail "The site does not use HTTPS"
fi

must_not_show ".env" "/.env" '^(APP_KEY|DB_PASSWORD)='
must_not_show "The git folder" "/.git/HEAD" '^ref: refs/'
must_not_show "The log file" "/storage/logs/laravel.log" '^\[[0-9]{4}-.*\] [a-z]+\.[A-Z]+:'
must_not_show "Telescope" "/telescope" '<title>[^<]*Telescope'
must_not_show "Horizon" "/horizon" '<title>[^<]*Horizon'

# With APP_DEBUG=true, a missing page answers with file names and a stack trace.
if get -H 'Accept: application/json' "$url/checklist-missing-page-$RANDOM" | grep -q '"trace":'; then
  fail "APP_DEBUG is on"
else
  pass "APP_DEBUG looks off"
fi

cookie=$(get -o /dev/null -D - "$url" | tr -d '\r' | grep -iE '^set-cookie: [^=]*[_-]session=')
if [[ -z $cookie ]]; then
  echo "skip  The home page sets no session cookie"
elif grep -qi '; *secure' <<<"$cookie"; then
  pass "The session cookie is sent only over HTTPS"
else
  fail "The session cookie is not marked Secure (SESSION_SECURE_COOKIE)"
fi

if [[ $(get -o /dev/null -w '%{http_code}' "$url/up") == 200 ]]; then
  pass "The health route /up answers"
else
  fail "The health route /up does not answer 200"
fi

exit $failed
