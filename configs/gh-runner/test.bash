#!/usr/bin/env bash
set -euo pipefail

script_directory=$(dirname "$(readlink -f "$0")")
fixture=$(mktemp -d)
trap 'rm -r -- "$fixture"' EXIT

# Keep the real collector out of the test, even when running as root.
cat >"$fixture/stat" <<'STAT'
#!/usr/bin/env bash
set -eu
[[ $* == '-f -c %b %f /fake/store' ]] || exit 1
if [[ $before == error ]]; then
  exit 7
elif [[ -s $fixture/collected ]]; then
  echo "$after"
else
  echo "$before"
fi
STAT
cat >"$fixture/nix-collect-garbage" <<'GC'
#!/usr/bin/env bash
set -eu
echo gc >>"$fixture/collected"
exit "$gc_status"
GC
chmod +x "$fixture/stat" "$fixture/nix-collect-garbage"
export PATH="$fixture:$PATH" fixture before after gc_status

check_gc() {
  local threshold=$1 expected=$2 calls=$3 result=0
  before=$4
  after=${5:-100 98}
  gc_status=${6:-0}
  : >"$fixture/collected"
  bash "$script_directory/nix-gc.bash" /fake/store "$threshold" \
    "$fixture/nix-collect-garbage" >"$fixture/log" 2>&1 || result=$?
  if [[ $result != "$expected" || $(wc -l <"$fixture/collected") != "$calls" ]]; then
    cat "$fixture/log" >&2
    echo "Unexpected status or GC count for threshold $threshold and blocks '$before'" >&2
    exit 1
  fi
}

check_gc 60 0 0 '1000 401'
grep -F 'Skipping Nix GC' "$fixture/log"
check_gc 60 0 1 '1000 400'
grep -F '2% used after Nix GC' "$fixture/log"
check_gc 60 0 1 '100 0' '100 35'
grep -F 'remains at or above 60%' "$fixture/log"
check_gc 60 42 1 '100 20' '100 90' 42
check_gc 60 1 1 '100 20' '0 0'
check_gc 60 1 0 '0 0'
check_gc 60 1 0 '100 101'
check_gc 60 1 0 'unavailable'
check_gc 60 7 0 error
check_gc 101 1 0 '100 80'
echo "GitHub runner Nix GC tests passed"
