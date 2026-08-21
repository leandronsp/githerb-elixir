defmodule GitherbWeb.UserLive.Login do
  use GitherbWeb, :live_view

  alias Githerb.Accounts

  @impl true
  def render(assigns) do
    # Sudo mode sends an already-signed-in user back here to prove it is still
    # them. Read through @current_scope so the lazy assign actually resolves.
    assigns =
      if assigns.current_scope do
        assign(assigns,
          title: "Confirm it is you",
          notice: "You need to reauthenticate before doing anything sensitive to this account."
        )
      else
        assign(assigns, title: "Sign in to githerb", notice: nil)
      end

    ~H"""
    <Layouts.auth flash={@flash} title={@title} notice={@notice}>
      <div
        :if={local_mail_adapter?()}
        class="mb-6 border border-[var(--gh-border-strong)] px-3 py-2 text-[0.8125rem]"
      >
        Mail is going to the local adapter. Sent messages are at <.link
          href="/dev/mailbox"
          class="text-primary underline"
        >/dev/mailbox</.link>.
      </div>

      <.form
        :let={f}
        for={@form}
        id="login_form_password"
        action={~p"/users/log-in"}
        phx-submit="submit_password"
        phx-trigger-action={@trigger_submit}
        class="flex flex-col gap-5"
      >
        <.input
          readonly={!!@current_scope}
          field={f[:email]}
          type="email"
          label="Email"
          autocomplete="username"
          spellcheck="false"
          required
          phx-mounted={JS.focus()}
        />
        <.input
          field={@form[:password]}
          type="password"
          label="Password"
          autocomplete="current-password"
          spellcheck="false"
        />
        <.button
          class="btn btn-primary w-full mt-3"
          name={@form[:remember_me].name}
          value="true"
          phx-disable-with="Signing in..."
        >
          Sign in
        </.button>
      </.form>

      <.form
        :let={f}
        for={@form}
        id="login_form_magic"
        action={~p"/users/log-in"}
        phx-submit="submit_magic"
        class="mt-8 border-t border-[var(--gh-border)] pt-6"
      >
        <p class="text-[0.8125rem] text-base-content/70">
          No password set yet? Get a one-time sign-in link by email.
        </p>
        <.input
          readonly={!!@current_scope}
          field={f[:email]}
          type="email"
          label="Email"
          autocomplete="username"
          spellcheck="false"
          required
          class="mt-4"
        />
        <button
          class="btn w-full mt-4 border-[var(--gh-border-strong)] bg-transparent"
          phx-disable-with="Sending..."
        >
          Email me a sign-in link
        </button>
      </.form>

      <:alternate :if={!@notice}>
        <span class="text-base-content/70">Need an account?</span>
        <.link navigate={~p"/users/register"} class="text-primary underline">Register</.link>
      </:alternate>
    </Layouts.auth>
    """
  end

  @impl true
  def mount(_params, _session, socket) do
    email =
      Phoenix.Flash.get(socket.assigns.flash, :email) ||
        get_in(socket.assigns, [:current_scope, Access.key(:user), Access.key(:email)])

    form = to_form(%{"email" => email}, as: "user")

    {:ok, assign(socket, form: form, trigger_submit: false)}
  end

  @impl true
  def handle_event("submit_password", _params, socket) do
    {:noreply, assign(socket, :trigger_submit, true)}
  end

  def handle_event("submit_magic", %{"user" => %{"email" => email}}, socket) do
    # Discarded on purpose: the reply must not reveal whether the email exists.
    _ =
      if user = Accounts.get_user_by_email(email) do
        Accounts.deliver_login_instructions(user, &url(~p"/users/log-in/#{&1}"))
      end

    info =
      "If your email is in our system, you will receive instructions for logging in shortly."

    {:noreply,
     socket
     |> put_flash(:info, info)
     |> push_navigate(to: ~p"/users/log-in")}
  end

  defp local_mail_adapter? do
    Application.get_env(:githerb, Githerb.Mailer)[:adapter] == Swoosh.Adapters.Local
  end
end
