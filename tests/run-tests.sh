#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
BUILD="$ROOT_DIR/bin/ssh-config-build"
WORK=$(mktemp -d)
trap 'rm -rf -- "$WORK"' EXIT

failures=0

check() {
  local label="$1"
  local expected="$2"
  local actual="$3"
  if [ "$expected" = "$actual" ]; then
    printf 'ok   %s\n' "$label"
    return 0
  fi
  printf 'FAIL %s\n  expected: %s\n  actual:   %s\n' "$label" "$expected" "$actual"
  failures=$((failures + 1))
}

mkdir -p "$WORK/fragments"

cat >"$WORK/fragments/a.conf" <<'FRAGMENT'
# alpha lives here
Host alpha
    User one

Host shared
    Port 22
FRAGMENT

cat >"$WORK/fragments/b.conf" <<'FRAGMENT'
Host shared
    Port 2200

Host beta
    User two
FRAGMENT

cat >"$WORK/manifest.toml" <<'MANIFEST'
[output]
header = "test manifest"

[[fragment]]
name = "alpha"
path = "fragments/a.conf"

[[fragment]]
name = "beta"
path = "fragments/b.conf"
MANIFEST

merged=$("$BUILD" --config "$WORK/manifest.toml")

check "header comes first" \
  "# test manifest" \
  "$(printf '%s\n' "$merged" | head -n 1)"

check "host order follows the manifest" \
  "Host alpha Host shared Host beta" \
  "$(printf '%s\n' "$merged" | grep '^Host ' | tr '\n' ' ' | sed 's/ $//')"

check "duplicate host is shadowed" \
  "0" \
  "$(printf '%s\n' "$merged" | grep -c 'Port 2200' || true)"

check "comment lines are dropped" \
  "0" \
  "$(printf '%s\n' "$merged" | grep -c '^# alpha lives here' || true)"

check "list mode names the fragments" \
  "alpha,beta" \
  "$("$BUILD" --config "$WORK/manifest.toml" --list | awk '{print $2}' | tr '\n' ',' | sed 's/,$//')"

check "check mode counts fragments" \
  "fragments: 2" \
  "$("$BUILD" --config "$WORK/manifest.toml" --check | head -n 1)"

"$BUILD" --config "$WORK/manifest.toml" --output "$WORK/out/ssh_config" >/dev/null 2>&1
check "output file is written" "3" "$(grep -c '^Host ' "$WORK/out/ssh_config")"

status=0
"$BUILD" --config "$WORK/absent.toml" >/dev/null 2>&1 || status=$?
check "missing manifest exits 2" "2" "$status"

if [ "$failures" -ne 0 ]; then
  printf '%d check(s) failed\n' "$failures"
  exit 1
fi

printf 'all checks passed\n'
