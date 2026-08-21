# A developer account you can sign in with straight away, so trying the thing
# does not start with a signup and a trip to the mailbox.
#
#     mix run priv/repo/seeds.exs
#
# Idempotent: running it again leaves what is already there alone.

alias Githerb.Accounts
alias Githerb.Accounts.Scope
alias Githerb.Accounts.User
alias Githerb.Repo
alias Githerb.Repositories

login = System.get_env("SEED_LOGIN", "you")
email = System.get_env("SEED_EMAIL", "you@githerb.local")
password = System.get_env("SEED_PASSWORD", "githerb is a git server")

user =
  case Repo.get_by(User, login: login) do
    %User{} = existing ->
      existing

    nil ->
      {:ok, created} = Accounts.register_user(%{login: login, email: email})

      created
      |> User.password_changeset(%{password: password})
      |> Ecto.Changeset.put_change(:confirmed_at, DateTime.utc_now(:second))
      |> Repo.update!()
  end

scope = Scope.for_user(user)

# Your own public key, if you have one, so a push works without another step.
for candidate <- ["id_ed25519.pub", "id_rsa.pub", "id_ecdsa.pub"],
    path = Path.join([System.user_home!(), ".ssh", candidate]),
    File.exists?(path) do
  case Accounts.add_ssh_key(scope, %{body: File.read!(path)}) do
    {:ok, key} -> IO.puts("  key    #{key.algorithm} #{key.fingerprint}")
    {:error, _changeset} -> :already_there
  end
end

for name <- ["site", "notes"] do
  case Repositories.create_repository(scope, %{name: name}) do
    {:ok, repository} -> IO.puts("  repo   #{login}/#{repository.name}")
    {:error, _changeset} -> :already_there
  end
end

IO.puts("""

  sign in at http://localhost:4000/users/log-in
    email     #{email}
    password  #{password}
""")
