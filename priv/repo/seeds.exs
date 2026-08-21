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

# A key, so a push works without another step. Defaults to the one make setup
# generated for this project, because the home directory inside the container is
# root's and not yours: ~/.ssh is not reachable from here.
key_file = System.get_env("SEED_KEY_FILE", "priv/ssh/client_key.pub")

if File.exists?(key_file) do
  case Accounts.add_ssh_key(scope, %{body: File.read!(key_file)}) do
    {:ok, key} -> IO.puts("  key    #{key.algorithm} #{key.fingerprint}")
    {:error, _changeset} -> IO.puts("  key    already registered")
  end
else
  IO.puts("  key    #{key_file} not found, add one at /settings/keys")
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

  push with the key above
    GIT_SSH_COMMAND="ssh -i #{key_file |> Path.rootname()}" \\
      git push ssh://git@localhost:2222/#{login}/site.git main
""")
