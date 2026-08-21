defmodule GitherbWeb.Layouts do
  @moduledoc """
  This module holds layouts and related functionality
  used by your application.
  """
  use GitherbWeb, :html

  alias Githerb.SSH.Endpoint
  alias Githerb.SSH.HostKeys

  # Embed all files in layouts/* within this module.
  # The default root.html.heex file contains the HTML
  # skeleton of your application, namely HTML headers
  # and other static content.
  embed_templates "layouts/*"

  @doc """
  Renders your app layout.

  This function is typically invoked from every template,
  and it often contains your application menu, sidebar,
  or similar.

  ## Examples

      <Layouts.app flash={@flash}>
        <h1>Content</h1>
      </Layouts.app>

  """
  attr :flash, :map, required: true, doc: "the map of flash messages"

  attr :current_scope, :map,
    default: nil,
    doc: "the current [scope](https://phoenix.hexdocs.pm/scopes.html)"

  slot :inner_block, required: true

  def app(assigns) do
    ~H"""
    <ul class="menu menu-horizontal w-full relative z-10 flex items-center gap-4 px-4 sm:px-6 lg:px-8 justify-end">
      <%= if @current_scope do %>
        <li>
          {@current_scope.user.email}
        </li>
        <li>
          <.link navigate={~p"/repositories"}>Repositories</.link>
        </li>
        <li>
          <.link navigate={~p"/settings/keys"}>SSH keys</.link>
        </li>
        <li>
          <.link href={~p"/users/settings"}>Settings</.link>
        </li>
        <li>
          <.link href={~p"/users/log-out"} method="delete">Log out</.link>
        </li>
      <% else %>
        <li>
          <.link href={~p"/users/register"}>Register</.link>
        </li>
        <li>
          <.link href={~p"/users/log-in"}>Log in</.link>
        </li>
      <% end %>
    </ul>
    <header class="navbar px-4 sm:px-6 lg:px-8">
      <div class="flex-1">
        <a href="/" class="flex-1 flex w-fit items-center gap-2">
          <img src={~p"/images/logo.svg"} width="36" />
          <span class="text-sm font-semibold">v{Application.spec(:phoenix, :vsn)}</span>
        </a>
      </div>
      <div class="flex-none">
        <ul class="flex flex-column px-1 space-x-4 items-center">
          <li>
            <a href="https://phoenixframework.org/" class="btn btn-ghost">Website</a>
          </li>
          <li>
            <a href="https://github.com/phoenixframework/phoenix" class="btn btn-ghost">GitHub</a>
          </li>
          <li>
            <.theme_toggle />
          </li>
          <li>
            <a href="https://phoenix.hexdocs.pm/overview.html" class="btn btn-primary">
              Get Started <span aria-hidden="true">&rarr;</span>
            </a>
          </li>
        </ul>
      </div>
    </header>

    <main class="px-4 py-20 sm:px-6 lg:px-8">
      <div class="mx-auto max-w-2xl space-y-4">
        {render_slot(@inner_block)}
      </div>
    </main>

    <.flash_group flash={@flash} />
    """
  end

  @doc """
  The shell for the pages an unauthenticated visitor sees.

  Two columns. The left one carries the form; the right one publishes this
  server's identity, which is the fingerprint a first connection has to be
  checked against, and the only channel to obtain it safely is not SSH.
  """
  attr :flash, :map, required: true
  attr :title, :string, required: true
  attr :notice, :string, default: nil
  slot :inner_block, required: true
  slot :alternate

  def auth(assigns) do
    assigns =
      assigns
      |> assign(:host_keys, HostKeys.all())
      |> assign(:ssh_host, Endpoint.host())
      |> assign(:ssh_port, Endpoint.port())

    ~H"""
    <main class="min-h-dvh grid grid-cols-1 lg:grid-cols-[34rem_1fr] xl:grid-cols-[36rem_1fr]">
      <div class="relative flex flex-col justify-between px-6 py-10 sm:px-10 sm:py-12 lg:px-14 border-b lg:border-b-0 lg:border-r border-[var(--gh-border)]">
        <p class="font-mono text-[0.9375rem] font-medium">
          <span class="text-base-content/60">git</span><span class="text-primary">herb</span>
        </p>

        <div class="my-auto w-full max-w-[22rem] py-12">
          <h1 class="font-mono text-2xl font-medium tracking-[-0.02em]">{@title}</h1>
          <p :if={@notice} class="mt-3 text-[0.8125rem] text-base-content/70">{@notice}</p>
          <div class="mt-8">
            {render_slot(@inner_block)}
          </div>
          <div :if={@alternate != []} class="mt-6 text-[0.8125rem]">
            {render_slot(@alternate)}
          </div>
        </div>

        <p class="font-mono text-xs text-[var(--gh-text-muted)]">
          githerb {Application.spec(:githerb, :vsn)} · self-hosted · SSH on {@ssh_port}
        </p>
      </div>

      <div class="bg-base-200 px-6 py-10 lg:px-16 lg:py-12 flex flex-col justify-center">
        <div class="w-full max-w-[38rem]">
          <h2 class="font-mono text-xs font-medium uppercase tracking-[0.09em] text-[var(--gh-text-muted)]">
            This server
          </h2>

          <p class="mt-4 font-mono text-[0.8125rem] break-all">
            git@{@ssh_host}:{@ssh_port}
          </p>

          <div :if={@host_keys != []} class="mt-8">
            <h2 class="font-mono text-xs font-medium uppercase tracking-[0.09em] text-[var(--gh-text-muted)]">
              Host key fingerprints
            </h2>
            <p class="mt-2 text-[0.8125rem] text-base-content/70">
              Compare these the first time you connect, before you answer yes.
            </p>
            <dl class="mt-4 border-t border-[var(--gh-border)]">
              <div
                :for={key <- @host_keys}
                class="flex flex-col gap-1 border-b border-[var(--gh-border)] py-3 sm:flex-row sm:items-baseline sm:gap-6"
              >
                <dt class="font-mono text-xs text-[var(--gh-text-muted)] sm:w-24 sm:shrink-0">
                  {key.algorithm}
                </dt>
                <dd class="font-mono text-[0.8125rem] break-all">{key.fingerprint}</dd>
              </div>
            </dl>
          </div>

          <div class="mt-8">
            <h2 class="font-mono text-xs font-medium uppercase tracking-[0.09em] text-[var(--gh-text-muted)]">
              ~/.ssh/config
            </h2>
            <pre class="mt-4 overflow-x-auto bg-base-300 px-4 py-4 font-mono text-[0.8125rem] leading-6 rounded-[2px]"><code>{ssh_config(@ssh_host, @ssh_port)}</code></pre>
            <p class="mt-3 text-[0.8125rem] text-base-content/70">
              With that block a remote is <span class="font-mono">githerb:you/repo.git</span>.
            </p>
          </div>
        </div>
      </div>

      <.flash_group flash={@flash} />
    </main>
    """
  end

  @doc """
  Shows the flash group with standard titles and content.

  ## Examples

      <.flash_group flash={@flash} />
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :id, :string, default: "flash-group", doc: "the optional id of flash container"

  def flash_group(assigns) do
    ~H"""
    <div id={@id} aria-live="polite">
      <.flash kind={:info} flash={@flash} />
      <.flash kind={:error} flash={@flash} />

      <.flash
        id="client-error"
        kind={:error}
        title={gettext("We can't find the internet")}
        phx-disconnected={
          show(".phx-client-error #client-error")
          |> JS.remove_attribute("hidden", to: ".phx-client-error #client-error")
        }
        phx-connected={hide("#client-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>

      <.flash
        id="server-error"
        kind={:error}
        title={gettext("Something went wrong!")}
        phx-disconnected={
          show(".phx-server-error #server-error")
          |> JS.remove_attribute("hidden", to: ".phx-server-error #server-error")
        }
        phx-connected={hide("#server-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>
    </div>
    """
  end

  @doc """
  Provides dark vs light theme toggle based on themes defined in app.css.

  See <head> in root.html.heex which applies the theme before page load.
  """
  def theme_toggle(assigns) do
    ~H"""
    <div class="card relative flex flex-row items-center border-2 border-base-300 bg-base-300 rounded-full">
      <div class="absolute w-1/3 h-full rounded-full border-1 border-base-200 bg-base-100 brightness-200 left-0 [[data-theme=light]_&]:left-1/3 [[data-theme=dark]_&]:left-2/3 [[data-theme-source=system]_&]:!left-0 transition-[left]" />

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="system"
      >
        <.icon name="hero-computer-desktop-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="light"
      >
        <.icon name="hero-sun-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="dark"
      >
        <.icon name="hero-moon-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>
    </div>
    """
  end

  @spec ssh_config(String.t(), :inet.port_number()) :: String.t()
  defp ssh_config(host, port) do
    """
    Host githerb
      HostName #{host}
      Port #{port}
      User git
      IdentityFile ~/.ssh/id_ed25519\
    """
  end
end
