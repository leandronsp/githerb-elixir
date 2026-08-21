.DEFAULT_GOAL := help

PORT ?= 2222
REPO ?= smoke.git
DC    = docker compose
RUN   = $(DC) run --rm
KEY   = $(CURDIR)/priv/ssh/client_key
SSH   = ssh -i $(KEY) -o IdentitiesOnly=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null
TMP   = /tmp/githerb-smoke

.PHONY: help setup up down restart wait logs ps psql console iex check test lint types compile format deps plt seed repos clean smoke

help: ## List the targets
	@grep -E '^[a-z-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN{FS=":.*?## "}{printf "  \033[36m%-13s\033[0m %s\n", $$1, $$2}'

setup: ## Generate the SSH keys and the priv directories (idempotent)
	@mkdir -p priv/ssh priv/repos
	@test -f priv/ssh/ssh_host_ed25519_key || ssh-keygen -q -t ed25519 -f priv/ssh/ssh_host_ed25519_key -N '' -C githerb-host
	@test -f priv/ssh/client_key || ssh-keygen -q -t ed25519 -f priv/ssh/client_key -N '' -C githerb-client
	@cp priv/ssh/client_key.pub priv/ssh/authorized_keys
	@chmod 600 priv/ssh/client_key
	@echo "priv/ssh ready"

up: setup ## Start the server in the background and wait for it to answer
	$(DC) up -d --build
	@$(MAKE) --no-print-directory wait
	@echo "web on http://localhost:4000"

down: ## Stop the server
	$(DC) down --remove-orphans

restart: ## Restart the server to reload the code
	$(DC) restart app
	@$(MAKE) --no-print-directory wait

wait: ## Wait until the daemon answers the SSH handshake
	@until ssh -o ConnectTimeout=2 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o BatchMode=yes -p $(PORT) probe@localhost true 2>&1 | grep -q 'Permission denied'; do sleep 1; done
	@echo "daemon answering on $(PORT)"

logs: ## Follow the server log
	$(DC) logs -f app

ps: ## Show the container state
	$(DC) ps

psql: ## Open a psql shell on the dev database
	$(DC) exec db psql -U postgres githerb_dev

console: ## Open a remote iex on the running server
	$(DC) exec app iex --sname console --cookie githerb --remsh githerb@githerb

iex: ## Open a local iex with the port published (an alternative to up, not both)
	$(RUN) --service-ports app iex -S mix

check: ## The gate: format, unused deps, warnings as errors, credo, dialyzer, tests
	$(RUN) app mix check

test: ## Run the suite
	$(RUN) app mix test

lint: ## Credo, strict
	$(RUN) app mix credo --strict

types: ## Dialyzer
	$(RUN) app mix dialyzer

compile: ## Compile with warnings as errors
	$(RUN) app mix compile --warnings-as-errors

format: ## Format the code
	$(RUN) app mix format

deps: ## Fetch dependencies
	$(RUN) app mix deps.get

plt: ## Build the Dialyzer PLT (slow, cached on a volume)
	$(RUN) app mix dialyzer --plt

seed: ## Create a dev account you can sign in with, and a repository or two
	$(RUN) app mix run priv/repo/seeds.exs

repos: ## List the served repositories and the last commit of each
	@find priv/repos -mindepth 2 -maxdepth 2 -name '*.git' 2>/dev/null | sort | while read -r r; do \
		printf '%-44s %s\n' "$${r#priv/repos/}" "$$(git --git-dir=$$r log --oneline -1 --all 2>/dev/null)"; \
	done

clean: ## Delete the served repositories and the smoke test scratch
	rm -rf priv/repos/* $(TMP)

smoke: ## End to end against the running server: sign up, key, repo, push, pull
	@bin/smoke.sh
