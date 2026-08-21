---
description: Layering and boundaries
globs: ["lib/**/*.ex"]
---

# Architecture

The domain is pure Elixir and the transport is a delivery detail. Today the only
transport is SSH; Phoenix will be the second one, not the centre.

## Modules

Under `lib/githerb/`, all in the `App` namespace, with the web layer in
`lib/githerb_web/`. No bounded-context directories until there is a second context to
separate from the first.

- `Githerb.GitCommand` — parses the `exec` line. Pure functions, no processes, no
  side effects. The most-tested module in the repo, and the one that decides what
  is allowed to run.
- `Githerb.Lock` — one process per repository, the aggregate root for a repository's
  serialisation. It owns the token and the queue.
- `Githerb.SSHChannel` — one process per SSH channel. Transport only: parses nothing,
  decides nothing, owns the `Port` and moves bytes.
- `Githerb.Events` — publish/subscribe over `Phoenix.PubSub`. It was a duplicate-key
  `Registry` before Phoenix landed; the interface did not change.
- `Githerb.SSHDaemon` — owns the listener's lifetime.
- `Githerb.Application` — the tree.

## Rules

- **The channel decides nothing.** It asks `Githerb.GitCommand` what the client
  wants, asks `Githerb.Lock` for permission, and pipes bytes. Any new rule about what
  is allowed goes in `GitCommand`, not in a clause of `handle_ssh_msg/2`.
- **The aggregate root owns mutation.** Nothing else grants or revokes a
  repository's token.
- **Parsing has no side effects.** `GitCommand.parse/1` returns a decision; the
  caller acts on it. It never touches the filesystem and never starts a process.
- **Events go out, commands come in.** When the event stream lands, processes
  broadcast what happened and never call the web layer back.
- **No protocol logic in the web layer.** A LiveView renders state and forwards
  commands. It never speaks git and never talks to a `Port`.
