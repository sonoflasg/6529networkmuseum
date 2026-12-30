#!/usr/bin/env bash
# Verify checksums and rerun the tests. Works from any directory copy of this package.
# Set REPRODUCE_OFFLINE=1 to run only the standard-library checks and skip the PR #161 copy tests.
set -euo pipefail
PY="${PYTHON:-python3}"
case "$PY" in
  /*) ;;
  */*) PY="$PWD/$PY" ;;
esac
cd "$(dirname "$0")"

export PYTHONDONTWRITEBYTECODE=1
unset PYTHONPATH

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "== Python =="
"$PY" --version

echo "== Checksums =="
if command -v sha256sum >/dev/null 2>&1; then
  sha256sum --quiet -c SHA256SUMS
else
  shasum -a 256 -c SHA256SUMS >/dev/null
fi
echo "checksums OK ($(wc -l < SHA256SUMS) files)"

echo "== Checker tests (standard library only) =="
( cd checker && "$PY" -S -m unittest discover -s . -p 'test_*.py' 2>&1 | tail -n 4 )

echo "== PR #161 copy tests (11 expected) =="
SKIP=0
if [ "${REPRODUCE_OFFLINE:-0}" = "1" ] || [ "${PIP_NO_INDEX:-0}" = "1" ]; then
  echo "SKIPPED: PR #161 copy tests need jsonschema, and offline mode is set (REPRODUCE_OFFLINE or PIP_NO_INDEX)."
  SKIP=1
elif ! "$PY" - <<'PYEOF'
import sys, urllib.request
try:
    urllib.request.urlopen("https://pypi.org/simple/jsonschema/", timeout=10).close()
except Exception as e:
    print(f"Could not reach PyPI: {e}", file=sys.stderr)
    sys.exit(1)
PYEOF
then
  echo "SKIPPED: PR #161 copy tests need jsonschema and its pinned dependencies from PyPI, which could not be reached (offline or no network access). The standard-library checker tests and retained examples do not need it."
  SKIP=1
fi

if [ "$SKIP" = "0" ]; then
  "$PY" -m venv "$TMP/venv"
  if ! "$TMP/venv/bin/python" -m pip install --disable-pip-version-check --quiet --no-cache-dir --require-hashes --only-binary=:all: -r requirements.txt > "$TMP/pip.log" 2>&1; then
    cat "$TMP/pip.log" >&2
    echo "FAILED: pinned dependency installation failed. This is not treated as an offline skip." >&2
    exit 1
  fi
  ( cd checker/pr161-copy && "$TMP/venv/bin/python" ../run_pr161_tests.py 2>&1 | tail -n 4 )
fi

echo "== Retained examples =="
cp -r checker evidence "$TMP/"
( cd "$TMP/checker" && "$PY" -S run_examples.py > "$TMP/examples.txt" )
cat "$TMP/examples.txt"
"$PY" -S - "$TMP/evidence/checker_results.json" evidence/checker_results.json <<'PYEOF'
import json, sys
from collections import Counter
a = json.load(open(sys.argv[1])); b = json.load(open(sys.argv[2]))
if a != b:
    print("MISMATCH: rerun results differ from evidence/checker_results.json"); sys.exit(1)
print("rerun matches evidence/checker_results.json:", len(a), "results", dict(Counter(r["decision"] for r in a)))
PYEOF

if [ "$SKIP" = "1" ]; then
  echo "== Standard-library checks passed; PR #161 copy tests were SKIPPED =="
else
  echo "== All checks passed =="
fi
