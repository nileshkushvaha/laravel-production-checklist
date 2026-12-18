#!/usr/bin/env bash
# Runs check.sh against a careless site and a careful one. Needs PHP.
set -eu
cd "$(dirname "$0")"

port=8765
router=$(mktemp)
trap 'kill "${server:-}" 2>/dev/null || true; rm -f "$router"' EXIT

cat > "$router" <<'PHP'
<?php
$careless = getenv('CARELESS') === '1';
$path = parse_url($_SERVER['REQUEST_URI'], PHP_URL_PATH);
header('Set-Cookie: demo-session=x; path=/; httponly'.($careless ? '' : '; secure'));
$open = [
    '/.env' => "APP_NAME=Demo\nAPP_KEY=base64:x\n",
    '/.git/HEAD' => "ref: refs/heads/main\n",
    '/storage/logs/laravel.log' => "[2026-12-18 10:00:00] production.ERROR: Oops\n",
    '/telescope' => '<title>Telescope - Demo</title>',
    '/horizon' => '<title>Horizon - Demo</title>',
];
if ($path === '/' || ($path === '/up' && ! $careless)) {
    echo 'Hello';
} elseif ($careless && isset($open[$path])) {
    echo $open[$path];
} else {
    http_response_code(404);
    echo json_encode(['message' => 'Not found'] + ($careless ? ['trace' => []] : []));
}
PHP

# $1: careless or not, $2: expected number of failures
expect() {
  CARELESS=$1 php -S "127.0.0.1:$port" "$router" >/dev/null 2>&1 &
  server=$!
  sleep 1
  result=$(./check.sh "http://127.0.0.1:$port" || true)
  kill "$server"
  wait "$server" 2>/dev/null || true
  found=$(grep -c '^FAIL' <<<"$result" || true)
  if [[ $found != "$2" ]]; then
    echo "Expected $2 failures, got $found:"
    echo "$result"
    exit 1
  fi
}

expect 1 9 # everything, and no HTTPS
expect 0 1 # only HTTPS, because the test server has none
echo "All checks work"
