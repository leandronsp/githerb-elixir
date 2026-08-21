---
description: Phoenix and LiveView rules, for when the web layer lands
globs: ["lib/githerb_web/**/*.ex"]
---

# Phoenix

Phoenix 1.8 with LiveView, Ecto and Postgres, generated with `mix phx.new` and
merged in by hand so the gate and the SSH side survived.

- Phoenix is a delivery detail. It renders what the domain publishes and forwards
  commands back. No git, no `Port`, no protocol parsing in `lib/githerb_web/`.
- LiveViews subscribe to the events the domain already emits. Never invent an
  event and a screen in the same change set, or the two end up shaped around each
  other instead of around the domain.
- `Phoenix.View` no longer exists. Do not reach for it.
- Router `scope` blocks carry an alias for every route inside. Do not repeat it
  per route.
- Forms: `to_form/2` assigned in the LiveView, `@form[:field]` in the template.
  Never `<.form let={f}>`, never `<.form for={@changeset}>`.
- Only the `app.js` and `app.css` bundles are supported. Import vendor
  dependencies into them. No external `src`/`href` in layouts, no inline
  `<script>` in templates.
- Tailwind v4: no `tailwind.config.js`, `@import "tailwindcss"` in `app.css`,
  design tokens as CSS variables in the root layout.
- Templates inline in `~H` sigils, no separate `.heex` files.
- User-facing text in English, like the rest of the repository.
