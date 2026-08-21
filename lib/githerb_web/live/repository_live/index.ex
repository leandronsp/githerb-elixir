defmodule GitherbWeb.RepositoryLive.Index do
  @moduledoc false

  use GitherbWeb, :live_view

  alias Githerb.Repositories
  alias Githerb.Repositories.Repository

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(:form, to_form(Repositories.change_repository(%Repository{})))
     |> assign(:repositories, Repositories.list_repositories(socket.assigns.current_scope))}
  end

  @impl true
  def handle_event("validate", %{"repository" => params}, socket) do
    changeset = Repositories.change_repository(%Repository{}, params)
    {:noreply, assign(socket, :form, to_form(changeset, action: :validate))}
  end

  def handle_event("create", %{"repository" => params}, socket) do
    case Repositories.create_repository(socket.assigns.current_scope, params) do
      {:ok, repository} ->
        {:noreply,
         socket
         |> put_flash(:info, "#{repository.name} is ready")
         |> push_navigate(to: ~p"/repositories/#{repository.name}")}

      {:error, changeset} ->
        {:noreply, assign(socket, :form, to_form(changeset, action: :insert))}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto max-w-3xl px-6 py-12">
        <h1 class="font-mono text-2xl font-medium tracking-[-0.02em]">Repositories</h1>

        <.form
          for={@form}
          id="new_repository"
          phx-change="validate"
          phx-submit="create"
          class="mt-8 flex flex-col gap-4 sm:flex-row sm:items-start"
        >
          <div class="flex-1">
            <.input field={@form[:name]} type="text" label="New repository" placeholder="site" />
          </div>
          <div class="w-full sm:w-40">
            <.input
              field={@form[:visibility]}
              type="select"
              label="Visibility"
              options={[{"Private", "private"}, {"Public", "public"}]}
            />
          </div>
          <.button class="btn btn-primary sm:mt-7" phx-disable-with="Creating...">Create</.button>
        </.form>

        <div :if={@repositories == []} class="mt-12 border-t border-[var(--gh-border)] pt-6">
          <p class="text-[0.9375rem] text-base-content/70">
            Nothing here yet. The name you pick becomes the last part of the git remote.
          </p>
        </div>

        <ul
          :if={@repositories != []}
          id="repositories"
          class="mt-12 border-t border-[var(--gh-border)]"
        >
          <li :for={repository <- @repositories} class="border-b border-[var(--gh-border)] py-4">
            <.link navigate={~p"/repositories/#{repository.name}"} class="flex items-baseline gap-3">
              <span class="font-mono text-[0.9375rem]">
                {@current_scope.user.login}/{repository.name}
              </span>
              <span class="font-mono text-xs uppercase tracking-[0.06em] text-[var(--gh-text-muted)]">
                {repository.visibility}
              </span>
            </.link>
          </li>
        </ul>
      </div>
    </Layouts.app>
    """
  end
end
