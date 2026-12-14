#!/usr/bin/env bash

failures=0

check_structure() {
  local d
  echo "== Phase 1: Structure =="
  for d in batches scripts tests/sample_batches; do
    if [[ -d "$d" ]]; then
      echo "[PASS] directory $d"
    else
      echo "[FAIL] missing directory $d" >&2
      failures=$((failures + 1))
    fi
  done
  if [[ -f tests/expected_output.txt ]]; then
    echo "[PASS] tests/expected_output.txt"
  else
    echo "[FAIL] missing tests/expected_output.txt" >&2
    failures=$((failures + 1))
  fi
}

check_scripts() {
  local script first
  echo "== Phase 2: Script hygiene and syntax =="
  for script in scripts/*.sh; do
    [[ -e "$script" ]] || continue
    first=$(head -n 1 "$script")
    if [[ "$first" != "#!/usr/bin/env bash" && "$first" != "#!/bin/bash" ]]; then
      echo "[FAIL] $script: bad shebang" >&2
      failures=$((failures + 1))
    fi
    if [[ ! -x "$script" ]]; then
      echo "[FAIL] $script: not executable" >&2
      failures=$((failures + 1))
    fi
    if bash -n "$script"; then
      echo "[PASS] $script: syntax OK"
    else
      echo "[FAIL] $script: syntax error" >&2
      failures=$((failures + 1))
    fi
  done
}

check_secrets() {
  echo "== Phase 3: Secret scan =="
  if grep -rnE --exclude="check_ledger.sh" \
       "CARD_NUMBER=|CVV=|SECRET_KEY=" batches/ scripts/; then
    echo "[FAIL] possible secret found" >&2
    failures=$((failures + 1))
  else
    echo "[PASS] no secrets found"
  fi
}

check_batches() {
  local f line_no tx_id category status amount extra before
  echo "== Phase 4: CSV schema validation =="
  for f in batches/*.csv; do
    [[ -e "$f" ]] || continue
    if [[ ! -s "$f" ]]; then
      echo "[FAIL] $f is empty" >&2
      failures=$((failures + 1))
      continue
    fi
    before=$failures
    line_no=0
    while IFS=, read -r tx_id category status amount extra || [[ -n "$tx_id" ]]; do
      line_no=$((line_no + 1))
      [[ -z "$tx_id$category$status$amount$extra" ]] && continue
      if [[ -z "$tx_id" || -z "$category" || -n "$extra" ]]; then
        echo "[FAIL] $f:$line_no wrong column layout" >&2
        failures=$((failures + 1))
      fi
      if [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
        echo "[FAIL] $f:$line_no invalid status '$status'" >&2
        failures=$((failures + 1))
      fi
      if [[ ! "$amount" =~ ^[0-9]+$ ]]; then
        echo "[FAIL] $f:$line_no invalid amount '$amount'" >&2
        failures=$((failures + 1))
      fi
    done < "$f"
    if (( failures == before )); then
      echo "[PASS] $f is valid"
    fi
  done
}

check_functional_test() {
  echo "== Phase 5: Functional test =="
  if diff -u <(./scripts/generate_ledger.sh tests/sample_batches) \
             tests/expected_output.txt; then
    echo "[PASS] report matches expected output"
  else
    echo "[FAIL] report differs from expected output" >&2
    failures=$((failures + 1))
  fi
}

check_structure
check_scripts
check_secrets
check_batches
check_functional_test

echo
if (( failures == 0 )); then
  echo "RESULT: ALL CHECKS PASSED!"
  exit 0
else
  echo "RESULT: $failures CHECK(S) FAILED!" >&2
  exit 1
fi
