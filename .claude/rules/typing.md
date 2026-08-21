---
description: Typing discipline
globs: ["lib/**/*.ex"]
---

# Typing discipline

Elixir 1.20 infers types across the whole program, and it is only as useful as
the shapes we hand it. This is how the app gets pyright-grade feedback without
a type checker bolted on.

- **Structs, never bare maps**, for anything that crosses a function boundary.
  An anonymous map is this language's `any`.
- **`@type t :: %__MODULE__{}` on every struct**, so specs elsewhere can name it.
- **`@spec` on every public function.** These become native signatures when
  Elixir 1.22 lands, so they are not throwaway.
- **Pattern match the expected struct in the function head**
  (`def f(%Command{} = command, ...)`). A runtime check that costs nothing and
  that the compiler infers from.
- **Closed sets are closed union types**, never free strings or magic integers:
  `@type mode :: :read | :write`, `@type reason :: :malformed | :unknown_service`.
- **Tagged tuples over booleans** when the caller needs to know why.
  `{:error, :nested_path}` beats `false`.
- **Illegal states unrepresentable.** If a value can only be one of four things,
  the type says four, and the function heads cover four.
- **Validate at the boundary, trust inward.** The SSH `exec` line and anything
  else that came off the wire is parsed once, into a shape the rest of the code
  can assume. Nothing downstream re-checks it.

The gate is `make check`: format, unused deps, `compile --warnings-as-errors`,
`credo --strict`, Dialyzer and the tests. Run it when a change set is done and
fix whatever it raises. It runs in the test env so `mix test` is not the odd one
out, and Dialyzer keeps a PLT per env on the `mix_plts` volume.

Dialyzer runs with `:unmatched_returns`, `:error_handling`, `:extra_return` and
`:missing_return`. When you deliberately discard a return, bind it to `_` with a
comment saying why. Never silence it by dropping a flag.
