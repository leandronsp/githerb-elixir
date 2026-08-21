defmodule GitherbWeb.KeyLive.Index do
  @moduledoc false

  use GitherbWeb, :live_view

  alias Githerb.Accounts
  alias Githerb.Accounts.SSHKey

  @impl true
  def mount(_params, _session, socket) do
    {:ok, socket |> assign(:form, blank_form()) |> load_keys()}
  end

  @impl true
  def handle_event("add", %{"ssh_key" => params}, socket) do
    case Accounts.add_ssh_key(socket.assigns.current_scope, params) do
      {:ok, key} ->
        {:noreply,
         socket
         |> put_flash(:info, "Added #{key.title}")
         |> assign(:form, blank_form())
         |> load_keys()}

      {:error, changeset} ->
        {:noreply, assign(socket, :form, to_form(changeset, action: :insert))}
    end
  end

  def handle_event("delete", %{"id" => id}, socket) do
    case Accounts.delete_ssh_key(socket.assigns.current_scope, String.to_integer(id)) do
      {:ok, key} -> {:noreply, socket |> put_flash(:info, "Removed #{key.title}") |> load_keys()}
      {:error, :not_found} -> {:noreply, put_flash(socket, :error, "That key is not yours")}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} current_scope={@current_scope}>
      <div class="mx-auto max-w-3xl px-6 py-12">
        <h1 class="font-mono text-2xl font-medium tracking-[-0.02em]">SSH keys</h1>
        <p class="mt-4 text-[0.9375rem] text-base-content/80">
          A key is how a push proves it is you. Paste the contents of a
          <span class="font-mono">.pub</span>
          file, never the private one.
        </p>

        <.form for={@form} id="new_key" phx-submit="add" class="mt-8 flex flex-col gap-4">
          <.input field={@form[:title]} type="text" label="Name" placeholder="work laptop" />
          <.input
            field={@form[:body]}
            type="textarea"
            label="Key"
            rows="4"
            placeholder="ssh-ed25519 AAAA..."
          />
          <div>
            <.button class="btn btn-primary" phx-disable-with="Adding...">Add key</.button>
          </div>
        </.form>

        <p
          :if={@keys == []}
          class="mt-12 border-t border-[var(--gh-border)] pt-6 text-[0.9375rem] text-base-content/70"
        >
          No keys yet, so nothing can push.
        </p>

        <ul :if={@keys != []} id="keys" class="mt-12 border-t border-[var(--gh-border)]">
          <li
            :for={key <- @keys}
            id={"key-#{key.id}"}
            class="flex items-start justify-between gap-6 border-b border-[var(--gh-border)] py-4"
          >
            <div class="min-w-0">
              <p class="text-[0.9375rem]">{key.title}</p>
              <p class="mt-1 font-mono text-[0.8125rem] break-all text-[var(--gh-text-muted)]">
                {key.algorithm} · {key.fingerprint}
              </p>
            </div>
            <button
              phx-click="delete"
              phx-value-id={key.id}
              data-confirm={"Remove #{key.title}?"}
              class="font-mono text-xs uppercase tracking-[0.06em] text-error"
            >
              remove
            </button>
          </li>
        </ul>
      </div>
    </Layouts.app>
    """
  end

  defp blank_form, do: to_form(Accounts.change_ssh_key(%SSHKey{}))

  defp load_keys(socket),
    do: assign(socket, :keys, Accounts.list_ssh_keys(socket.assigns.current_scope))
end
