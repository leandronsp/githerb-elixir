# githerb

Iron rules. Everything here was paid for with a broken run.

## Language

English in the repository. Code, comments, moduledocs, test names, make targets,
README, commit messages. Portuguese belongs in the chat, nowhere else.

## Everything runs in docker

The local Elixir is older than the one `mix.exs` requires, so `mix test` on the
host fails before it does anything. Never run `mix` directly. Use the Makefile:

- `make up` / `make down` / `make restart` for the server
- `make smoke` is the end-to-end proof: it drives a real browser through signup,
  keys and repository creation, then pushes and pulls with the real git binary.
  It needs `agent-browser` on the PATH and the stack up.
- `make seed` creates a signed-in-ready account and a repository or two.
- `make check` is the gate: format, unused deps, warnings as errors, credo,
  dialyzer, tests. Run it when a change set is done.
- `make test` for the suite, `make smoke` for the end-to-end path
- `make console` for a remote iex on the running node
- `make repos` to see what is served

Changing `mix.exs`, the `Dockerfile` or anything under `config/` needs
`make down && make up`, not `make restart`: the CMD, the deps and the config are
baked at build or boot time.

Two surfaces on one node: SSH on 2222 and Phoenix on 4000. `make wait` only
checks the SSH handshake, so check the web with `curl -sf localhost:4000`.

`make restart` after editing anything in `lib/`. The container recompiles on
boot, so a running daemon keeps serving the old module until it restarts, and the
symptom on the client is `bad line length character`.

Never wait on the daemon with `nc -z localhost 2222`. Docker's port proxy accepts
the connection before anything is listening inside, so it reports success while
the app is still compiling. `make up` and `make restart` already wait on the real
SSH handshake.

## make console can kill the server

`iex --remsh` runs the shell process on the remote node, and when that shell
reads EOF the whole node goes down with it, exit 0, no error in the log. Ctrl-D
in `make console` stops the git server. Leave the console with `Ctrl+G` then `q`.

The compose service carries `restart: unless-stopped` because of this. The server
comes back on its own; `make wait` blocks until it answers again.

## Never touch priv/repos from the host while the server is up

Delete served repositories through the container, `docker compose exec -T app rm
-rf priv/repos/<name>`. Deleting from the host leaves the server's `File.dir?`
seeing the directory for a moment, so it skips `git init` and `receive-pack` dies
with `does not appear to be a git repository`.

`priv/ssh` and `priv/repos` are local state and never get committed. `make setup`
recreates the keys.

## OTP swallows crashes in the SSH channel

`ssh_client_channel` wraps every callback. A raise inside `handle_ssh_msg/2` is
caught by `catch error:_ -> do_the_close`, and a `function_clause` on an
`{:EXIT, _, _}` message inside `handle_msg/2` is caught the same way. Both close
the connection with no log and no stacktrace. The client sees `could not read
from remote repository` and the server says nothing.

So: a silent connection drop is a crash until proven otherwise, and `handle_msg/2`
must keep its catch-all clause. The channel process runs with `trap_exit` on, so
every `Port` it opens delivers an `{:EXIT, port, :normal}` to the mailbox.

## SSH identity

`is_auth_key/3` runs in the connection handler process, and that process's pid
is the `connection_ref` a channel later receives. That is the whole mechanism
behind `Githerb.SSH.Identity`, and it was proven by experiment, not inferred.

An offered key is only a candidate: a client with several keys in its agent
offers each until the server accepts, and only then signs. `connectfun` fires
once, in the same process, after a signature verified, and that is what promotes
the last offer. A channel that finds no authenticated identity refuses.

## Tests

TDD, and the cycle is not done at green. Break the clause the test is supposed to
protect and confirm that exact test fails. Two clauses shipped green here that no
test was actually covering.

`~H` is an uppercase sigil, so it does not process escape sequences. A `\n`
written inside it stays two characters, and `mix format` will happily turn
`text={"a\nb"}` into the literal attribute `text="a\nb"`, which removes the last
chance for it to mean anything. Build multi-line snippets in a function and
interpolate the result.

A LiveView test that drives a form must submit through `render_submit`, and a
browser driving one must go through `form.requestSubmit()`. Setting `.value` and
clicking tells LiveView nothing.

`@current_scope` is a lazy assign from `on_mount`. Reading it inside a component
slot never resolves it, which silently drops whatever depended on it. Read it in
the LiveView's own template or pass it down as an attribute.

`assert_receive` matches anywhere in the mailbox, so it never asserts order. Read
messages one at a time with `receive` when order is the thing under test.

`Githerb.GitCommand`'s service table is a security boundary, not styling. Anything
not in it would be forwarded as a git subcommand. Adding a service means adding a
test.

## Locking

Only `receive-pack` takes the repository token. `upload-pack` is a read and git
allows a clone concurrent with a push, so gating both would invent a bottleneck
git does not have.

The token is monitored on purpose. `release` lives in the channel's
`:exit_status` clause, and a channel that dies mid-push never reaches it.

## Rules files

Mandatory reading before writing code, all under `.claude/rules/`:

- `elixir.md` — control flow, OTP, typespecs, tests, anti-patterns
- `typing.md` — the shapes we hand the compiler, and why the gate is not wired yet
- `architecture.md` — what each module is allowed to know and decide
- `phoenix.md` — the web layer's boundary, for when it lands

## Commits

Conventional prefix, present imperative, lowercase after the prefix, no emoji.
The message explains why, not who wrote it. Never mention AI, agents or Claude.
Stage files explicitly. One logical change per commit.
