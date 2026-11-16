# ---------------------------------------------------------------------------
# OpenTofu multi-cloud template - task runner
#   make help
# Targets marked [FREE] never create cloud resources. [COST] targets do.
# ---------------------------------------------------------------------------
ENV ?= dev
ENV_DIR := envs/$(ENV)
# Optional extra tfvars file inside the env folder, e.g. VARFILE=smoke.local.tfvars
VARFILE ?=
VAR_ARGS := $(if $(VARFILE),-var-file=$(VARFILE),)
TF_PLUGIN_CACHE_DIR ?= $(HOME)/.tofu.d/plugin-cache
export TF_PLUGIN_CACHE_DIR

.PHONY: help check quick fmt test sync-envs sync-interface init plan cost apply smoke destroy clean

help: ## Show this help
	@grep -hE '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk 'BEGIN{FS=":.*## "}{printf "  \033[36m%-15s\033[0m %s\n",$$1,$$2}'

check: ## [FREE] fmt + drift guards + validate + all mocked tests (no credentials)
	@mkdir -p $(TF_PLUGIN_CACHE_DIR) && bash scripts/check.sh

quick: ## [FREE] check without tofu test
	@mkdir -p $(TF_PLUGIN_CACHE_DIR) && bash scripts/check.sh --quick

fmt: ## [FREE] format every .tf / .tftest.hcl / .tfvars file
	tofu fmt -recursive

test: ## [FREE] mocked tests for one env only (ENV=dev)
	cd $(ENV_DIR) && tofu init -backend=false -input=false >/dev/null && tofu test

sync-envs: ## [FREE] copy envs/dev shared files to sit/uat/prod
	@for e in sit uat prod; do mkdir -p envs/$$e/tests; \
	  cp envs/dev/main.tf envs/dev/variables.tf envs/dev/outputs.tf envs/$$e/; \
	  cp envs/dev/tests/env.tftest.hcl envs/$$e/tests/; done; echo "synced dev -> sit, uat, prod"

sync-interface: ## [FREE] copy modules/_interface/variables.tf into every cloud stack
	@for c in aws azure gcp tencentcloud; do cp modules/_interface/variables.tf modules/$$c/stack/variables.tf; done; echo "synced"

init: ## [FREE] tofu init with the real backend (ENV=dev)
	cd $(ENV_DIR) && tofu init

plan: init ## [FREE*] real plan against the cloud (*read-only API calls; needs credentials)
	cd $(ENV_DIR) && tofu plan $(VAR_ARGS) -out=tfplan && tofu show -json tfplan > plan.json
	@python3 scripts/cost-report.py $(ENV_DIR)/plan.json

cost: ## [FREE] re-print the billable-resource report for the last plan
	@test -f $(ENV_DIR)/plan.json || { echo "no plan yet - run 'make plan ENV=$(ENV)' first"; exit 1; }
	@python3 scripts/cost-report.py $(ENV_DIR)/plan.json

apply: ## [COST] apply the saved plan (ENV=dev). prod needs ALLOW_PROD=yes
	@test -f $(ENV_DIR)/tfplan || { echo "run 'make plan ENV=$(ENV)' first"; exit 1; }
	@if [ "$(ENV)" = "prod" ] && [ "$(ALLOW_PROD)" != "yes" ]; then echo "refusing to apply prod without ALLOW_PROD=yes"; exit 1; fi
	@python3 scripts/cost-report.py $(ENV_DIR)/plan.json
	@printf '\n\033[33mThis creates billable resources in $(ENV). Type the environment name to continue: \033[0m'; \
	  read ans; [ "$$ans" = "$(ENV)" ] || { echo aborted; exit 1; }
	cd $(ENV_DIR) && tofu apply tfplan && rm -f tfplan

smoke: ## [FREE] curl every load balancer of ENV until the hello page answers
	bash scripts/smoke-test.sh $(ENV)

destroy: ## [STOPS COST] destroy everything in ENV (asks for confirmation)
	@if [ "$(ENV)" = "prod" ] && [ "$(ALLOW_PROD)" != "yes" ]; then echo "refusing to destroy prod without ALLOW_PROD=yes"; exit 1; fi
	cd $(ENV_DIR) && tofu destroy $(VAR_ARGS)

clean: ## [FREE] remove local .terraform dirs, plans and test artefacts (keeps state!)
	find . -type d -name .terraform -prune -exec rm -rf {} +
	find . -name tfplan -delete -o -name plan.json -delete