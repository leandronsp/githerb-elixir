# githerb

A git server you host yourself, written in Elixir. The transport is SSH, served by the `:ssh`
application that ships with OTP, and the git protocol itself is not
reimplemented: the SSH channel opens a `Port` to the git binary and becomes a
pipe of bytes between the client and the `git-receive-pack` or `git-upload-pack`
on the other side.

## How it works

When you run `git push`, the client opens an SSH session and sends a single
`exec` with the string `git-receive-pack '/repo.git'`. For `clone` and `pull` the
string is `git-upload-pack '/repo.git'`. After that the channel only carries
bytes.

`Githerb.SSHChannel` implements the `:ssh_server_channel` behaviour, which underneath
is a `gen_server` from OTP itself. Messages split like this:

- `handle_ssh_msg/2` receives what comes from the SSH protocol, meaning the
  `:exec` and the client's `:data`.
- `handle_msg/2` receives the rest of the process mailbox, including git's
  `{port, {:data, _}}` and `{port, {:exit_status, _}}`.

The catch-all clause of `handle_msg/2` is not decorative. The channel process
runs with `trap_exit` on, so the `Port` from `git init` delivers an
`{:EXIT, port, :normal}` to the mailbox. Without that clause OTP handles the
`function_clause` by closing the connection silently, and the client only sees
`could not read from remote`.

`Githerb.GitCommand` translates the `exec` line and is the only thing that decides
what runs. Three services and nothing else, `git-upload-pack`,
`git-receive-pack` and `git-upload-archive`, which makes its table an allowlist.
Before it, any token became a git subcommand, and `ssh githerb "gc 'x.git'"`
reached `git gc`. The parser covers the forms the protocol docs allow: command
name dashed or spaced, path absolute, relative, with a tilde, and sq-quoted with
an embedded quote escaped as `'\''`. `test/git_command_test.exs` pins all of
them.

`Githerb.Lock` is one process per repository, started on demand and registered in a
`Registry`. It does not run git, it hands out a token. The channel is the one
that runs it, because it already owns the `Port` and cannot delegate that without
making every byte of the packfile hop through one more process. Only
`receive-pack` asks for a token: `upload-pack` is a read, and git accepts a clone
concurrent with a push without trouble, so asking for a token on both would
create a bottleneck git does not have.

The token is monitored. A channel that dies mid-push frees the repository by
itself, otherwise `release` would never arrive and the queue would stall forever.

`Githerb.SSHDaemon` is a GenServer that holds the daemon ref and stops it on
shutdown, since `:ssh.daemon/2` starts the listener inside the `:ssh`
application's own tree. `Githerb.Application` puts it under supervision, so the
server comes up with the app.

The repository is created on demand on the first push, under `priv/repos/`. That
is our decision, not git behaviour. GitHub refuses a push to a repository that
does not exist, because there a repository is a record with an owner and a
visibility before it is a directory.

## Running

Everything goes through docker. The container's Elixir is newer than the local
one and it is the one that counts.

```bash
make          # list the targets
make up       # generate the keys if missing, build and start everything
make logs     # follow the log
make restart  # reload the code after editing lib/
make down     # stop it
```

One node serves two surfaces: git over SSH on 2222 and Phoenix on 4000. Postgres
runs as a second container. Changing `mix.exs`, the `Dockerfile` or `config/`
needs `make down && make up`, since `make restart` only reloads `lib/`.

`make seed` creates an account you can sign in with right away, registers the key
`make setup` generated for this project, and gives it a couple of repositories. It saves starting every look at this thing with a signup and a
trip to the mailbox. Override with `SEED_LOGIN`, `SEED_EMAIL`, `SEED_PASSWORD`, `SEED_KEY_FILE`.

`make up` calls `make setup` first, which creates `priv/ssh` and `priv/repos` if
they are not there yet. The keys and the served repositories stay out of git.

`ssh_host_ed25519_key` is the server's identity. `client_key` is yours, and
`authorized_keys` is what lets it in. The `:ssh` application reads both
directories through the `system_dir` and `user_dir` options.

To avoid repeating `GIT_SSH_COMMAND` on every command, a block in
`~/.ssh/config`:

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

Then it is `git push githerb:my-repo.git main`.

## Events

`Githerb.Events` is publish/subscribe over `Phoenix.PubSub`. It was a duplicate-key
`Registry` while the project had no dependencies, and the interface did not
change when Phoenix brought a pub/sub of its own into the tree. Subscribers
receive `{Githerb.Events, event}` so a `handle_info/2` can tell our messages apart.

The `:repos` topic carries the queue lifecycle and what each channel finished:

```elixir
{:granted, "priv/repos/x.git"}
{:queued, "priv/repos/x.git", 2}
{:released, "priv/repos/x.git"}
{:finished, "priv/repos/x.git", "receive-pack", 0}
```

Subscribe from `make console` and run a push to watch it. A read never appears as
`:granted` or `:queued`, because `upload-pack` does not take the token.

## Console

`make console` opens a remote `iex` on the node that is serving, without starting
a second BEAM. The container has a fixed hostname, so the node is always
`githerb@githerb`.

Leave it with `Ctrl+G` then `q`. **Ctrl-D takes the server down with it**: the
remsh shell runs on the remote node, and an EOF there halts the whole node, exit
0, nothing in the log. The compose service carries `restart: unless-stopped` for
exactly this, so it comes back on its own.

To work interactively instead of detached, `make iex` starts an `iex -S mix` with
the port published. The two compete for 2222, so use one or the other.

## Tests

`make test` runs the suite, which is where the `exec` translation and the queue
semantics live. It does not need a running server.

`make check` is the gate: format, unused deps, `compile --warnings-as-errors`,
`credo --strict`, Dialyzer and the tests. Every public function carries a
`@spec`, closed sets are union types and the parse result is a struct, so
Dialyzer has real shapes to work with. `make plt` builds its cache, which lives
on a volume because it takes minutes and only changes when the deps do.

## Smoke tests

With the server up, `make smoke` walks the whole product: it signs up in a real
browser, reads the magic link out of the local mailbox the way a person reads
their email, registers a freshly generated SSH key, creates a repository, then
pushes, clones and pulls with the real git binary, and finishes by proving an
unregistered key cannot get in. It prints a report and exits non-zero if any
step fails. It needs `agent-browser` on the PATH.

```bash
make smoke   # sign up, register a key, create a repository, push, clone, pull
make repos   # list what is served and the last commit of each
make clean   # delete the served repositories and the scratch
```

`make test` covers the same ground without a browser:
`test/githerb/ssh/integration_test.exs` starts a daemon on an ephemeral port and
drives it with the real git binary, including the refusals.

## State

Branches and pull requests are not here yet. Push and pull on `main` are.

The client's SSH `:eof` is ignored, and there is no half-close on an Erlang
`Port`: you cannot close only git's stdin without closing the whole port. Push
and clone do not depend on it because the protocol closes on the flush packet,
but a bare `ssh githerb "git-upload-pack 'you/site.git'" < /dev/null` hangs.

The repository queue waits forever, with no timeout. A push that arrives behind
another one hangs until its turn, and that is what we want to see for now. A
real server would refuse after a while.
