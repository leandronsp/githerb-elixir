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

A cláusula catch-all de `handle_msg/2` não é decorativa. O processo do canal roda
com `trap_exit` ligado, então a `Port` do `git init` entrega um `{:EXIT, port,
:normal}` na caixa postal. Sem ela o OTP trata o `function_clause` fechando a
conexão em silêncio, e o cliente só vê `could not read from remote`.

`App.GitCommand` traduz a linha do `exec` e é a única coisa que decide o que roda.
São três serviços e nada mais, `git-upload-pack`, `git-receive-pack` e
`git-upload-archive`, o que faz da tabela dele uma allowlist. Antes dela qualquer
token virava subcomando do git, e `ssh githerb "gc 'x.git'"` chegava no `git gc`.
O parse cobre as formas que a doc do protocolo permite: nome de comando com traço
ou com espaço, path absoluto, relativo, com til, e sq-quoted com aspa embutida
escapada como `'\''`. `test/git_command_test.exs` fixa todas.

`App.Repo` é um processo por repositório, criado sob demanda e registrado num
`Registry`. Ele não executa git, dá senha. Quem executa é o canal, que já é dono
da `Port` e não pode delegar isso sem fazer cada byte do packfile saltar um
processo a mais. Só `receive-pack` pede senha: `upload-pack` é leitura, e o git
aceita clone concorrente com push sem problema, então pedir senha nos dois criaria
um gargalo que o git não tem.

A senha é monitorada. Um canal que morre no meio do push libera o repositório
sozinho, senão o `release` nunca chegaria e a fila travava para sempre.

`App.SSHDaemon` é um GenServer que segura o ref do daemon e o derruba no shutdown,
já que `:ssh.daemon/2` sobe o listener dentro da árvore da própria app `:ssh`.
`App.Application` põe ele sob supervisão, então o servidor sobe junto com a app.

O repositório é criado sob demanda no primeiro push, em `priv/repos/`. Isso é uma
decisão nossa, não comportamento do git. O GitHub recusa push para repositório
inexistente porque lá o repositório é um registro com dono e visibilidade antes de
ser um diretório.

## Rodando

Tudo passa por docker. O Elixir do container é mais novo que o local e é ele que
vale.

```bash
make          # lista os targets
make up       # gera as chaves se faltarem, builda e sobe o servidor
make logs     # segue o log
make restart  # recarrega o codigo depois de editar lib/
make down     # derruba
```

`make up` chama `make setup` antes, que cria `priv/ssh` e `priv/repos` se ainda não
existirem. As chaves e os repositórios servidos ficam fora do git.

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

Daí é `git push githerb:meu-repo.git main`.

## Console

`make console` abre um `iex` remoto no nó que está servindo, sem subir um segundo
BEAM. O container tem hostname fixo, então o nó é sempre `githerb@githerb`.

Para trabalhar interativamente em vez de detached, `make iex` sobe um `iex -S mix`
com a porta publicada. Os dois disputam a 2222, então use um ou outro.

## Testes

`make test` roda a suite do parse, que é onde mora a tradução do `exec`. Ela não
precisa de servidor no ar.

## Smoke tests

Com o servidor no ar, `make smoke` roda os três em sequência. Eles cobrem o caminho
inteiro, do handshake ao packfile, nos dois sentidos.

```bash
make smoke-push    # cria o repositorio bare e grava o commit
make smoke-clone   # traz o commit de volta pelo git-upload-pack
make smoke-pull    # segundo push e pull incremental no clone
make repos         # lista o que esta servido e o ultimo commit de cada
make clean         # apaga os repositorios servidos e o scratch
```

O `smoke-pull` não é redundante com o clone. Clone é o caso trivial, o cliente não
tem nada e recebe tudo. Pull exerce a negociação `have`/`want`, onde o servidor
precisa calcular o delta contra o que o cliente já tem.

O `smoke-push` apaga o repositório de teste por dentro do container, com
`docker compose exec`, e não pelo host. Apagando pelo host o `File.dir?` do
servidor ainda enxerga o diretório por um instante, pula o `git init` e o
`receive-pack` morre com `does not appear to be a git repository`.

## Estado

O `:eof` que o cliente manda pelo SSH é ignorado, e não existe meia-abertura em
`Port` do Erlang: não dá para fechar só o stdin do git sem fechar a porta inteira.
Push e clone não dependem disso porque o protocolo fecha no flush packet, mas um
`ssh githerb "git-upload-pack 'x.git'" < /dev/null` pendura.

Não há autorização por repositório, qualquer chave em `authorized_keys` empurra
para qualquer nome.

A fila do repositório espera para sempre, sem timeout. Um push que chegue atrás
de outro fica pendurado até a vez dele, e é isso que a gente quer ver por
enquanto. Um servidor de verdade recusaria depois de um tempo.
