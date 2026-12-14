#!/usr/bin/env bash
set -euo pipefail

store=$1
threshold=$2
gc_command=$3

if [[ ! $threshold =~ ^([1-9]?[0-9]|100)$ ]]; then
  echo "Invalid Nix store usage threshold $threshold" >&2
  exit 1
fi

measure_usage() {
  local blocks total free
  blocks=$(stat -f -c '%b %f' "$store")
  if [[ ! $blocks =~ ^([1-9][0-9]*)\ ([0-9]+)$ ]]; then
    echo "Cannot determine filesystem usage for $store" >&2
    exit 1
  fi
  total=${BASH_REMATCH[1]}
  free=${BASH_REMATCH[2]}
  if ((free > total)); then
    echo "Invalid free block count for $store" >&2
    exit 1
  fi
  usage=$(((total - free) * 100 / total))
}

# The listener is still offline. A failed check prevents it from taking a job.
cd /
measure_usage
if ((usage < threshold)); then
  echo "$store filesystem is $usage% used, below $threshold%. Skipping Nix GC."
  exit 0
fi

echo "$store filesystem is $usage% used, at or above $threshold%. Running Nix GC."
"$gc_command"
measure_usage
echo "$store filesystem is $usage% used after Nix GC."
if ((usage >= threshold)); then
  echo "Usage remains at or above $threshold%. Check retained data and GC roots." >&2
fi
