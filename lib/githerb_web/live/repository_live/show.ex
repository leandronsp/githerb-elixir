defmodule GitherbWeb.RepositoryLive.Show do
  @moduledoc false

  use GitherbWeb, :live_view

  alias Githerb.Repositories
  alias Githerb.SSH.Endpoint

  @impl true
  def mount(%{"name" => name}, _session, socket) do
    case Repositories.get_repository(socket.assigns.current_scope, name) do
      {:ok, repository} ->
        {:ok,
         socket
         |> assign(:repository, repository)
         |> assign(:remote, remote(socket.assigns.current_scope.user.login, repository.name))}

      {:error, :not_found} ->
        {:ok,
         socket |> put_flash(:error, "No such repository") |> push_navigate(to: ~p"/repositories")}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto max-w-3xl px-6 py-12">
        <p class="font-mono text-xs uppercase tracking-[0.09em] text-[var(--gh-text-muted)]">
          {@repository.visibility} repository
        </p>
        <h1 class="mt-2 font-mono text-2xl font-medium tracking-[-0.02em]">
          {@current_scope.user.login}/{@repository.name}
        </h1>

        <p class="mt-6 font-mono text-[0.8125rem] break-all" id="remote">{@remote}</p>

        <section class="mt-10">
          <h2 class="font-mono text-xs font-medium uppercase tracking-[0.09em] text-[var(--gh-text-muted)]">
            Start from an existing folder
          </h2>
          <.snippet id="push" text={first_push(@remote)} />
        </section>

        <section class="mt-10">
          <h2 class="font-mono text-xs font-medium uppercase tracking-[0.09em] text-[var(--gh-text-muted)]">
            Or clone it
          </h2>
          <.snippet id="clone" text={"git clone #{@remote}"} />
        </section>

        <section class="mt-10">
          <h2 class="font-mono text-xs font-medium uppercase tracking-[0.09em] text-[var(--gh-text-muted)]">
            Day to day
          </h2>
          <.snippet id="daily" text={daily()} />
          <p class="mt-3 text-[0.8125rem] text-base-content/70">
            Pushing needs your SSH key registered. <.link
              navigate={~p"/settings/keys"}
              class="text-primary underline"
            >Manage keys</.link>.
          </p>
        </section>
      </div>
    </Layouts.app>
    """
  end

  attr :id, :string, required: true
  attr :text, :string, required: true

  defp snippet(assigns) do
    ~H"""
    <pre
      id={@id}
      class="mt-4 overflow-x-auto bg-base-200 px-4 py-4 font-mono text-[0.8125rem] leading-6 rounded-[2px]"
    ><code>{@text}</code></pre>
    """
  end

  @spec remote(String.t(), String.t()) :: String.t()
  defp remote(login, name),
    do: "ssh://git@#{Endpoint.host()}:#{Endpoint.port()}/#{login}/#{name}.git"

  @spec daily() :: String.t()
  defp daily do
    """
    git pull
    git push\
    """
  end

  @spec first_push(String.t()) :: String.t()
  defp first_push(remote) do
    """
    git init -b main
    git add .
    git commit -m "first"
    git remote add origin #{remote}
    git push -u origin main\
    """
  end
end
