#!/usr/bin/env bash
# Tests for ci/hygiene.sh. Each case builds a throwaway git repo with one
# tracked file and checks the script's exit code.
set -uo pipefail

here=$(cd "$(dirname "$0")/../.." && pwd)
hygiene="$here/ci/hygiene.sh"
fails=0

patterns=$(mktemp)
printf '%s\n' 'secretbotname' '192\.168\.' > "$patterns"

# expect <name> <wanted-exit> <file-content>
expect() {
  local name=$1 want=$2 content=$3 dir rc
  dir=$(mktemp -d)
  git -C "$dir" init -q
  printf '%s\n' "$content" > "$dir/file.txt"
  git -C "$dir" add file.txt
  (cd "$dir" && "$hygiene" "$patterns" >/dev/null 2>&1)
  rc=$?
  rm -rf "$dir"
  if [ "$rc" -eq "$want" ]; then echo "PASS $name"; else echo "FAIL $name (exit $rc, want $want)"; fails=$((fails + 1)); fi
}

expect clean-tree            0 'nothing to see here'
expect forbidden-word        1 'runs the SecretBotName service'
expect private-ip            1 'host at 192.168.1.1'
expect tailnet-ip            1 'peer 100.98.1.2'
expect doc-ip-allowed        0 'example 192.0.2.10 and 198.51.100.7 and 203.0.113.9'
expect private-key-header    1 '-----BEGIN OPENSSH PRIVATE KEY-----'
expect tailscale-key         1 'key tskey-auth-abc123'
expect gitlab-token          1 'token glpat-abc123'
expect version-not-ip        0 'ansible-core 2.19.11'

# The checker and this test must contain the patterns they look for, so
# those two paths are exempt; the same content anywhere else still fails.
expect_path() {
  local name=$1 want=$2 path=$3 content=$4 dir rc
  dir=$(mktemp -d)
  git -C "$dir" init -q
  mkdir -p "$dir/$(dirname "$path")"
  printf '%s\n' "$content" > "$dir/$path"
  git -C "$dir" add "$path"
  (cd "$dir" && "$hygiene" "$patterns" >/dev/null 2>&1)
  rc=$?
  rm -rf "$dir"
  if [ "$rc" -eq "$want" ]; then echo "PASS $name"; else echo "FAIL $name (exit $rc, want $want)"; fails=$((fails + 1)); fi
}

expect_path checker-exempt   0 ci/hygiene.sh            'host at 192.168.1.1'
expect_path test-exempt      0 tests/ci/hygiene_test.sh 'key tskey-auth-abc123'
expect_path other-not-exempt 1 ci/other.sh              'host at 192.168.1.1'

rm -f "$patterns"
[ "$fails" -eq 0 ]
