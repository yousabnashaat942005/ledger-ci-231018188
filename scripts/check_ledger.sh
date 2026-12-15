#!/usr/bin/env bash

failures=0

fail() {
    echo "[FAIL] $1"
    (( failures++ ))
}

pass() {
    echo "[PASS] $1"
}

check_structure() {
    echo "== Phase 1: Structure =="
    local dir
    for dir in batches scripts tests/sample_batches; do
        if [[ -d "$dir" ]]; then
            pass "Directory '$dir' exists."
        else
            fail "Missing directory '$dir'."
        fi
    done
    if [[ -f "tests/expected_output.txt" ]]; then
        pass "File 'tests/expected_output.txt' exists."
    else
        fail "Missing file 'tests/expected_output.txt'."
    fi
}

check_scripts() {
    echo "== Phase 2: Script hygiene =="
    local script first_line
    for script in scripts/*.sh; do
        if [[ ! -e "$script" ]]; then
            fail "No shell scripts found in scripts/."
            return
        fi
        first_line=$(head -n 1 "$script")
        if [[ "$first_line" == "#!/usr/bin/env bash" || "$first_line" == "#!/bin/bash" ]]; then
            pass "Valid shebang in '$script'."
        else
            fail "Invalid shebang in '$script'."
        fi
        if [[ -x "$script" ]]; then
            pass "'$script' is executable."
        else
            fail "'$script' is not executable."
        fi
        if bash -n "$script" 2>/dev/null; then
            pass "'$script' passes syntax check."
        else
            fail "'$script' has a syntax error."
        fi
    done
}

check_secrets() {
    echo "== Phase 3: Secret scan =="
    local hits
    hits=$(grep -rnE --exclude="check_ledger.sh" "CARD_NUMBER=|CVV=|SECRET_KEY=" batches/ scripts/ 2>/dev/null)
    if [[ -z "$hits" ]]; then
        pass "No secrets detected."
    else
        fail "Potential secret leak detected."
        echo "$hits"
    fi
}

check_batches() {
    echo "== Phase 4: CSV schema =="
    local filepath tx_id category status amount extra line_no
    for filepath in batches/*.csv; do
        if [[ ! -s "$filepath" ]]; then
            fail "'$filepath' is empty or missing."
            continue
        fi
        line_no=0
        while IFS=, read -r tx_id category status amount extra; do
            (( line_no++ ))
            if [[ -z "$tx_id" || -z "$category" || -n "$extra" ]]; then
                fail "$filepath line $line_no: expected exactly 4 columns."
                continue
            fi
            if [[ ! "$status" =~ ^(APPROVED|DECLINED|FLAGGED)$ ]]; then
                fail "$filepath line $line_no: invalid status '$status'."
            fi
            if [[ ! "$amount" =~ ^[0-9]+$ ]]; then
                fail "$filepath line $line_no: invalid amount '$amount'."
            fi
        done < "$filepath"
        pass "'$filepath' checked ($line_no rows)."
    done
}

check_functional_test() {
    echo "== Phase 5: Functional test =="
    if diff -u <(./scripts/generate_ledger.sh tests/sample_batches) tests/expected_output.txt >/dev/null 2>&1; then
        pass "Generated report matches tests/expected_output.txt."
    else
        fail "Generated report does not match tests/expected_output.txt."
    fi
}

check_structure
check_scripts
check_secrets
check_batches
check_functional_test

echo ""
if (( failures == 0 )); then
    echo "RESULT: ALL CHECKS PASSED!"
    exit 0
else
    echo "RESULT: $failures CHECK(S) FAILED!" >&2
    exit 1
fi
