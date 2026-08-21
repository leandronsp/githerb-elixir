---
description: Layering and boundaries
globs: ["lib/**/*.ex"]
---

# Architecture

The domain is pure Elixir and the transport is a delivery detail. Today the only
transport is SSH; Phoenix will be the second one, not the centre.

## Modules

Flat under `lib/`, all in the `App` namespace. No bounded-context directories
until there is a second context to separate from the first.

- `App.GitCommand` — parses the `exec` line. Pure functions, no processes, no
  side effects. The most-tested module in the repo, and the one that decides what
  is allowed to run.
- `App.Lock` — one process per repository, the aggregate root for a repository's
  serialisation. It owns the token and the queue.
- `App.SSHChannel` — one process per SSH channel. Transport only: parses nothing,
  decides nothing, owns the `Port` and moves bytes.
- `App.Events` — publish/subscribe over a duplicate-key `Registry`. Stdlib only,
  no dependency, single node.
- `App.SSHDaemon` — owns the listener's lifetime.
- `App.Application` — the tree.

## Rules

- **The channel decides nothing.** It asks `App.GitCommand` what the client
  wants, asks `App.Lock` for permission, and pipes bytes. Any new rule about what
  is allowed goes in `GitCommand`, not in a clause of `handle_ssh_msg/2`.
- **The aggregate root owns mutation.** Nothing else grants or revokes a
  repository's token.
- **Parsing has no side effects.** `GitCommand.parse/1` returns a decision; the
  caller acts on it. It never touches the filesystem and never starts a process.
- **Events go out, commands come in.** When the event stream lands, processes
  broadcast what happened and never call the web layer back.
- **No protocol logic in the web layer.** A LiveView renders state and forwards
  commands. It never speaks git and never talks to a `Port`.
