#!/usr/bin/env bash
# Fail if any tracked file in the current git repo contains something that
# must never be published: a word from the private patterns file, an IPv4
# address outside the RFC 5737 documentation ranges, a private key header,
# or a Tailscale / GitLab token.
#
# Usage: ci/hygiene.sh <patterns-file>   (one extended regex per line)
set -uo pipefail

if [ $# -ne 1 ] || [ ! -r "$1" ]; then
  echo "usage: $0 <patterns-file>" >&2
  exit 2
fi
patterns=$1
found=0

report() { echo "hygiene: $1"; found=1; }

# Tracked files, NUL-separated (binary files are skipped via grep -I).
# The checker and its test have to contain the patterns, so they are exempt.
files() { git ls-files -z -- . ':!ci/hygiene.sh' ':!tests/ci/hygiene_test.sh'; }

# 1. Private patterns (case-insensitive).
grep -v '^[[:space:]]*$' "$patterns" > "${TMPDIR:-/tmp}/hygiene-patterns.$$"
while IFS= read -r hit; do
  report "forbidden pattern: $hit"
done < <(files | xargs -0 grep -I -n -i -E -f "${TMPDIR:-/tmp}/hygiene-patterns.$$" 2>/dev/null)
rm -f "${TMPDIR:-/tmp}/hygiene-patterns.$$"

# 2. Secrets that look the same everywhere.
while IFS= read -r hit; do
  report "secret-like string: $hit"
done < <(files | xargs -0 grep -I -n -E -e '-----BEGIN [A-Z ]*PRIVATE KEY-----' -e 'tskey-' -e 'glpat-' 2>/dev/null)

# 3. IPv4 addresses, except 192.0.2.0/24, 198.51.100.0/24, 203.0.113.0/24.
ip_re='([0-9]{1,3}\.){3}[0-9]{1,3}'
while IFS= read -r hit; do
  line=${hit#*:*:}
  while IFS= read -r ip; do
    case "$ip" in
      192.0.2.*|198.51.100.*|203.0.113.*) ;;
      *) report "IP address $ip in ${hit%%:*}" ;;
    esac
  done < <(printf '%s\n' "$line" | grep -oE "$ip_re")
done < <(files | xargs -0 grep -I -n -E "$ip_re" 2>/dev/null)

exit "$found"
