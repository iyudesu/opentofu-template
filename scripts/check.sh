#!/usr/bin/env bash
# ---------------------------------------------------------------------------
# ZERO-COST verification of the whole template.
#   * needs NO cloud credentials and makes NO cloud API calls
#   * every provider is mocked inside `tofu test`
#   * only network use: downloading providers on the first `tofu init`
#
# Usage:  ./scripts/check.sh            # everything
#         ./scripts/check.sh --quick    # skip tofu test (fmt + drift + validate)
# ---------------------------------------------------------------------------
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"
QUICK="${1:-}"

# Credentials are never needed - make sure none leak into the run by accident.
unset AWS_PROFILE AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN \
      ARM_CLIENT_ID ARM_CLIENT_SECRET ARM_SUBSCRIPTION_ID ARM_TENANT_ID \
      GOOGLE_APPLICATION_CREDENTIALS GOOGLE_CREDENTIALS \
      TENCENTCLOUD_SECRET_ID TENCENTCLOUD_SECRET_KEY 2>/dev/null || true
export AWS_EC2_METADATA_DISABLED=true
export TF_IN_AUTOMATION=1
# Share one provider download across all folders (~400 MB instead of ~3 GB).
export TF_PLUGIN_CACHE_DIR="${TF_PLUGIN_CACHE_DIR:-$HOME/.tofu.d/plugin-cache}"
mkdir -p "$TF_PLUGIN_CACHE_DIR"

ENVS=(dev sit uat prod)
SHARED_ENV_FILES=(main.tf variables.tf outputs.tf tests/env.tftest.hcl)
CLOUDS=(aws azure gcp tencentcloud)
FAIL=0
pass() { printf '  \033[32mPASS\033[0m %s\n' "$1"; }
fail() { printf '  \033[31mFAIL\033[0m %s\n' "$1"; FAIL=1; }
step() { printf '\n\033[1m== %s\033[0m\n' "$1"; }

step "0. Tooling"
command -v tofu >/dev/null || { echo "tofu not found - see TESTPLAN.md step 0"; exit 1; }
tofu version | head -1
TOFU_MINOR=$(tofu version -json 2>/dev/null | python3 -c 'import json,sys;print(json.load(sys.stdin)["terraform_version"])' 2>/dev/null || tofu version | head -1 | sed 's/[^0-9.]//g')
case "$TOFU_MINOR" in 1.[0-8].*) fail "OpenTofu >= 1.9 required (found $TOFU_MINOR)"; exit 1;; *) pass "OpenTofu $TOFU_MINOR";; esac

step "1. Formatting (tofu fmt -check)"
if tofu fmt -check -recursive >/dev/null; then pass "all files formatted"; else
  fail "run 'tofu fmt -recursive' - unformatted files:"; tofu fmt -check -recursive || true; fi

step "2. Drift guards"
for c in "${CLOUDS[@]}"; do
  if diff -q modules/_interface/variables.tf "modules/$c/stack/variables.tf" >/dev/null; then
    pass "modules/$c/stack/variables.tf matches the common interface"
  else fail "modules/$c/stack/variables.tf drifted from modules/_interface (run 'make sync-interface')"; fi
done
for e in "${ENVS[@]:1}"; do
  for f in "${SHARED_ENV_FILES[@]}"; do
    if diff -q "envs/dev/$f" "envs/$e/$f" >/dev/null; then :; else fail "envs/$e/$f differs from envs/dev/$f (run 'make sync-envs')"; fi
  done
done
[ $FAIL -eq 0 ] && pass "envs/{sit,uat,prod} shared files identical to envs/dev"
if grep -rEn --include='*.tf' --include='*.tfvars' '(AKIA[0-9A-Z]{16}|secret_key *= *"[^"]+"|client_secret *= *"[^"]+")' envs modules >/dev/null; then
  fail "possible hard-coded credential found:"; grep -rEn --include='*.tf' --include='*.tfvars' '(AKIA[0-9A-Z]{16}|secret_key *= *"[^"]+"|client_secret *= *"[^"]+")' envs modules || true
else pass "no hard-coded cloud credentials"; fi

step "3. init + validate (offline backend, no credentials)"
DIRS=(modules/platform)
for c in "${CLOUDS[@]}"; do DIRS+=("modules/$c/stack"); done
for e in "${ENVS[@]}"; do DIRS+=("envs/$e"); done
for d in "${DIRS[@]}"; do
  if (cd "$d" && tofu init -backend=false -input=false -no-color >/tmp/tofu-init.log 2>&1); then
    if out=$(cd "$d" && tofu validate -no-color 2>&1); then pass "$d"; else fail "$d"; echo "$out"; fi
  else fail "$d (init)"; cat /tmp/tofu-init.log; fi
done

if [ "$QUICK" != "--quick" ]; then
  step "4. Unit + integration tests (tofu test, all providers mocked)"
  for d in "${DIRS[@]}"; do
    if out=$(cd "$d" && tofu test -no-color 2>&1); then
      pass "$d - $(echo "$out" | grep -Eo '[0-9]+ passed, [0-9]+ failed' | tail -1)"
    else fail "$d"; echo "$out" | grep -vE '^\s*$' | grep -v 'Warning: Argument is deprecated' | tail -40; fi
  done
fi

step "5. Optional linters (skipped when not installed)"
# Will show error about dynamic provider, consider tofu -lint instead if needed 
if command -v tflint >/dev/null; then (tflint --recursive --minimum-failure-severity=error && pass "tflint") || fail "tflint"; else echo "  skip tflint"; fi
if command -v trivy >/dev/null; then (trivy config --exit-code 0 --severity HIGH,CRITICAL --quiet . && pass "trivy config (report only)") || true; else echo "  skip trivy"; fi

echo
if [ $FAIL -eq 0 ]; then printf '\033[32mALL CHECKS PASSED - nothing was created, nothing was billed.\033[0m\n'; else printf '\033[31mSOME CHECKS FAILED\033[0m\n'; exit 1; fi
