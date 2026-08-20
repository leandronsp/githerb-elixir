# githerb

Um servidor git escrito em Elixir. O transporte é SSH, servido pela app `:ssh` que
já vem no OTP, e o protocolo git em si não é reimplementado: o canal SSH abre uma
`Port` para o binário do git e vira um cano de bytes entre o cliente e o
`git-receive-pack` ou `git-upload-pack` do outro lado.

## Como funciona

Quando você roda `git push`, o cliente abre uma sessão SSH e manda um único `exec`
com a string `git-receive-pack '/repo.git'`. Para `clone` e `pull` a string é
`git-upload-pack '/repo.git'`. Depois disso o canal só transporta bytes.

`App.SSHChannel` implementa o behaviour `:ssh_server_channel`, que por baixo é um
`gen_server` do próprio OTP. A divisão de mensagens é essa:

- `handle_ssh_msg/2` recebe o que vem do protocolo SSH, ou seja o `:exec` e os
  `:data` do cliente.
- `handle_msg/2` recebe o resto da caixa postal do processo, incluindo os
  `{port, {:data, _}}` e o `{port, {:exit_status, _}}` do git.

O repositório é criado sob demanda no primeiro push, em `priv/repos/`. Isso é uma
decisão nossa, não comportamento do git. O GitHub recusa push para repositório
inexistente porque lá o repositório é um registro com dono e visibilidade antes de
ser um diretório.

## Setup local

As chaves SSH e os repositórios servidos vivem em `priv/` e ficam fora do git.
Recrie assim:

```bash
mkdir -p priv/ssh priv/repos
ssh-keygen -t ed25519 -f priv/ssh/ssh_host_ed25519_key -N '' -C githerb-host
ssh-keygen -t ed25519 -f priv/ssh/client_key -N '' -C githerb-client
cp priv/ssh/client_key.pub priv/ssh/authorized_keys
chmod 600 priv/ssh/client_key
```

O `ssh_host_ed25519_key` é a identidade do servidor. O `client_key` é a sua, e o
`authorized_keys` é o que autoriza ela a entrar. A app `:ssh` lê os dois
diretórios pelas opções `system_dir` e `user_dir`.

Para não repetir `GIT_SSH_COMMAND` em todo comando, um bloco no `~/.ssh/config`:

```
Host githerb
  HostName localhost
  Port 2222
  User git
  IdentityFile ~/Documents/code/githerb/priv/ssh/client_key
  IdentitiesOnly yes
  StrictHostKeyChecking no
  UserKnownHostsFile /dev/null
```

## Subindo o daemon

O Elixir do container é mais novo que o local e é ele que vale. Tudo roda por
docker.

```bash
docker compose run --rm --service-ports app iex -S mix
```

No prompt do `iex`:

```elixir
:ssh.daemon(2222,
  system_dir: ~c"priv/ssh",
  user_dir: ~c"priv/ssh",
  ssh_cli: {App.SSHChannel, []},
  auth_methods: ~c"publickey"
)
```

Depois de editar `lib/ssh_channel.ex`, `recompile()` no mesmo prompt. Sem isso o
daemon continua servindo o módulo velho, e o sintoma é o cliente reclamando de
`bad line length character`.

## Smoke tests

Os três passos abaixo cobrem o caminho inteiro, do handshake ao packfile. Assumem
o bloco `Host githerb` do `~/.ssh/config`.

**1. O canal recebe o exec.** Prova SSH, autenticação por chave e o parse do
comando, sem git nenhum no meio.

```bash
ssh githerb "git-upload-pack 'qualquer.git'"
```

**2. Um push cria o repositório e grava o commit.**

```bash
cd /tmp && rm -rf t && mkdir t && cd t
git init -q && echo oi > a.txt && git add a.txt && git commit -qm first
git push githerb:novo.git main
```

Confira no disco, do lado do servidor:

```bash
ls priv/repos/novo.git/refs/heads/
git --git-dir=priv/repos/novo.git log --oneline
```

**3. O clone traz de volta.** Fecha o outro lado do protocolo, o
`git-upload-pack`.

```bash
cd /tmp && rm -rf c && git clone githerb:novo.git c && cat c/a.txt
```

## Estado

O daemon é levantado à mão pelo `iex` e ainda não tem árvore de supervisão. Não há
autorização por repositório, qualquer chave em `authorized_keys` empurra para
qualquer nome. O GenServer por repositório, que vai enfileirar pushes concorrentes
em vez de deixar o git recusar no lock, ainda não existe.
