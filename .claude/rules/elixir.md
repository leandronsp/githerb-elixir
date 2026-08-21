---
description: Elixir/OTP patterns, idioms, and anti-patterns
globs: ["lib/**/*.ex", "test/**/*.exs"]
---

# Elixir/OTP

## Control flow

- **Multi-clause functions** over `if/else` for dispatch. The decision belongs in
  the function head.
- **No `unless`.** Use a negated match or a guard.
- **`case` only for matching an already-computed value.** Never nest a `case`
  inside a `case`, extract the inner match into a helper.
- **`with` for a chain that can fail**, where each step returns
  `{:ok, _}` / `{:error, reason}`. Let the error propagate instead of writing an
  `else` that flattens every reason into one.
- **Lookup tables over conditional ladders.** A module attribute map keyed by the
  incoming value, then `Map.fetch/2`. When the set is closed, the table is also
  an allowlist.
- Bind `if`/`case` results to variables, never mutate.
- Lists have no index access. `Enum.at/2`.
- Struct fields are `struct.field`, never map access.
- Predicates end in `?`, never start with `is_`.
- `String.to_atom/1` on anything that came from outside is a memory leak.

```elixir
# GOOD
defp guard(:write, repo), do: Repo.acquire(repo) && repo
defp guard(:read, _repo), do: nil

# BAD
guard = if mode == :write, do: Repo.acquire(repo) && repo, else: nil
```

## OTP

- `@impl true` on every callback, of any behaviour.
- `:temporary` restart for processes that carry per-request state. Restarting one
  with an empty queue is worse than letting the next caller start a fresh one.
- Monitor whoever holds a resource. A `release` that lives in a callback never
  runs when the caller dies first.
- Let supervisors clean up. Do not write shutdown bookkeeping by hand.
- A process that owns a `Port` cannot delegate the traffic without paying a copy
  per message. Keep the owner and the pipe together.

## Typespecs

- `@spec` on every public function. Skip them on callbacks, `@impl true` already
  says what the shape is.
- `@type t :: %__MODULE__{}` on every struct.
- `String.t()` not `string()`, `binary()` for raw bytes, `term()` not `any()`,
  `[type()]` not `list(type())`.

## Naming and size

- Domain names, types over primitives. Single letters only as loop iterators.
- Modules under 200 lines. When one grows past that, it is holding two things.

## Comments

- Explain why, and protocol details that the code cannot show. The wire format of
  a git `exec` line deserves a comment, `defp via(name)` does not.
- Never narrate what the code already says.

## Tests

- `start_supervised!/1` when a test needs a process, so cleanup is automatic.
- `Process.sleep/1` in a test is a smell. Prefer `Process.monitor/1` plus
  `assert_receive {:DOWN, ...}`, or a message from the process itself. When a
  sleep is genuinely the only way to order two events, say so in a comment.
- `assert_receive` matches anywhere in the mailbox. It cannot assert order. Read
  with `receive` one at a time when order is what is under test.

## Anti-patterns

- `if/else` for dispatch, `unless` anywhere, `cond` matching a single value.
- Nested `case` inside `case`.
- `do_something(true)` / `do_something(false)` naming.
- Defensive guards on internal code. Validate at the boundary, trust inward.
- God modules.
