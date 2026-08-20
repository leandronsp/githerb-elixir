.DEFAULT_GOAL := help

PORT ?= 2222
REPO ?= smoke.git
DC    = docker compose
RUN   = $(DC) run --rm
KEY   = $(CURDIR)/priv/ssh/client_key
SSH   = ssh -i $(KEY) -o IdentitiesOnly=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null
TMP   = /tmp/githerb-smoke

.PHONY: help setup up down restart wait logs ps console iex test compile format repos clean smoke smoke-push smoke-clone smoke-pull

help: ## Lista os targets
	@grep -E '^[a-z-]+:.*?## ' $(MAKEFILE_LIST) | awk 'BEGIN{FS=":.*?## "}{printf "  \033[36m%-13s\033[0m %s\n", $$1, $$2}'

setup: ## Gera as chaves SSH e os diretorios em priv (idempotente)
	@mkdir -p priv/ssh priv/repos
	@test -f priv/ssh/ssh_host_ed25519_key || ssh-keygen -q -t ed25519 -f priv/ssh/ssh_host_ed25519_key -N '' -C githerb-host
	@test -f priv/ssh/client_key || ssh-keygen -q -t ed25519 -f priv/ssh/client_key -N '' -C githerb-client
	@cp priv/ssh/client_key.pub priv/ssh/authorized_keys
	@chmod 600 priv/ssh/client_key
	@echo "priv/ssh pronto"

up: setup ## Sobe o servidor em background e espera ele responder
	$(DC) up -d --build
	@$(MAKE) --no-print-directory wait

down: ## Derruba o servidor
	$(DC) down --remove-orphans

restart: ## Reinicia o servidor para recarregar o codigo
	$(DC) restart app
	@$(MAKE) --no-print-directory wait

wait: ## Espera o daemon responder o handshake SSH
	@until ssh -o ConnectTimeout=2 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o BatchMode=yes -p $(PORT) probe@localhost true 2>&1 | grep -q 'Permission denied'; do sleep 1; done
	@echo "daemon respondendo na $(PORT)"

logs: ## Segue o log do servidor
	$(DC) logs -f app

ps: ## Mostra o estado do container
	$(DC) ps

console: ## Abre um iex remoto no servidor que esta rodando
	$(DC) exec app iex --sname console --cookie githerb --remsh githerb@githerb

iex: ## Abre um iex local com a porta publicada (alternativa ao up, nao os dois)
	$(RUN) --service-ports app iex -S mix

test: ## Roda a suite
	$(RUN) app mix test

compile: ## Compila
	$(RUN) app mix compile

format: ## Formata o codigo
	$(RUN) app mix format

repos: ## Lista os repositorios servidos e o ultimo commit de cada
	@for r in priv/repos/*.git; do \
		[ -d "$$r" ] || continue; \
		printf '%-40s %s\n' "$$r" "$$(git --git-dir=$$r log --oneline -1 --all 2>/dev/null)"; \
	done

clean: ## Apaga os repositorios servidos e o scratch dos smoke tests
	rm -rf priv/repos/* $(TMP)

smoke: smoke-push smoke-clone smoke-pull ## Roda os smoke tests contra o servidor no ar
	@echo "smoke ok"

smoke-push: ## 1. Push cria o repositorio bare e grava o commit
	@rm -rf $(TMP)/push && mkdir -p $(TMP)/push
	@$(DC) exec -T app rm -rf priv/repos/$(REPO)
	@cd $(TMP)/push && git init -q && echo oi > a.txt && git add a.txt \
		&& git -c user.email=smoke@githerb -c user.name=smoke commit -qm smoke
	@cd $(TMP)/push && GIT_SSH_COMMAND="$(SSH) -p $(PORT)" git push -q ssh://git@localhost:$(PORT)/$(REPO) main
	@git --git-dir=priv/repos/$(REPO) log --oneline -1 --all \
		&& echo "push ok: priv/repos/$(REPO) gravado"

smoke-clone: ## 2. Clone traz o commit de volta pelo git-upload-pack
	@rm -rf $(TMP)/clone
	@GIT_SSH_COMMAND="$(SSH) -p $(PORT)" git clone -q ssh://git@localhost:$(PORT)/$(REPO) $(TMP)/clone
	@cat $(TMP)/clone/a.txt > /dev/null && echo "clone ok: a.txt voltou"

smoke-pull: ## 3. Segundo push e pull incremental (negociacao have/want)
	@cd $(TMP)/push && echo tchau > b.txt && git add b.txt \
		&& git -c user.email=smoke@githerb -c user.name=smoke commit -qm segundo
	@cd $(TMP)/push && GIT_SSH_COMMAND="$(SSH) -p $(PORT)" git push -q ssh://git@localhost:$(PORT)/$(REPO) main
	@cd $(TMP)/clone && GIT_SSH_COMMAND="$(SSH) -p $(PORT)" git pull -q
	@test -f $(TMP)/clone/b.txt && echo "pull ok: b.txt chegou no clone"
