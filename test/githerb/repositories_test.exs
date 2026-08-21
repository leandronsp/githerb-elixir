defmodule Githerb.RepositoriesTest do
  use Githerb.DataCase, async: false

  import Githerb.AccountsFixtures

  alias Githerb.Repositories

  setup do
    root = Path.join(System.tmp_dir!(), "repos-#{System.unique_integer([:positive])}")
    Application.put_env(:githerb, :repos_root, root)

    on_exit(fn ->
      _ = File.rm_rf(root)
      Application.delete_env(:githerb, :repos_root)
    end)

    {:ok, root: root, scope: user_scope_fixture()}
  end

  describe "create_repository/2" do
    test "writes the row and a bare repository on disk", %{scope: scope, root: root} do
      assert {:ok, repository} = Repositories.create_repository(scope, %{name: "site"})
      assert repository.name == "site"
      assert repository.visibility == :private

      path = Path.join([root, scope.user.login, "site.git"])
      assert File.dir?(path)
      assert File.read!(Path.join(path, "HEAD")) =~ "refs/heads/main"
    end

    test "the name is lowercased and the .git suffix is refused", %{scope: scope} do
      assert {:ok, repository} = Repositories.create_repository(scope, %{name: "Site"})
      assert repository.name == "site"

      assert {:error, changeset} = Repositories.create_repository(scope, %{name: "other.git"})
      assert "does not need the .git suffix" in errors_on(changeset).name
    end

    test "a name that would not survive a path is refused", %{scope: scope} do
      for bad <- [".hidden", "-flag", "with space", "a/b", "UPPER CASE"] do
        assert {:error, _} = Repositories.create_repository(scope, %{name: bad})
      end
    end

    test "the same name twice on one account is refused", %{scope: scope} do
      assert {:ok, _} = Repositories.create_repository(scope, %{name: "site"})
      assert {:error, changeset} = Repositories.create_repository(scope, %{name: "site"})
      assert "already exists on this account" in errors_on(changeset).name
    end

    test "two accounts may both have a site", %{scope: scope} do
      assert {:ok, _} = Repositories.create_repository(scope, %{name: "site"})
      assert {:ok, _} = Repositories.create_repository(user_scope_fixture(), %{name: "site"})
    end
  end

  describe "list_repositories/1 and get_repository/2" do
    test "list returns only the scope's own, by name", %{scope: scope} do
      {:ok, _} = Repositories.create_repository(scope, %{name: "zeta"})
      {:ok, _} = Repositories.create_repository(scope, %{name: "alpha"})
      {:ok, _} = Repositories.create_repository(user_scope_fixture(), %{name: "other"})

      assert Enum.map(Repositories.list_repositories(scope), & &1.name) == ["alpha", "zeta"]
    end

    test "get finds mine and not theirs", %{scope: scope} do
      theirs = user_scope_fixture()
      {:ok, _} = Repositories.create_repository(theirs, %{name: "secret"})

      assert {:error, :not_found} = Repositories.get_repository(scope, "secret")
      assert {:error, :not_found} = Repositories.get_repository(scope, "missing")
    end
  end

  describe "authorize/4" do
    test "the owner may read and write", %{scope: scope, root: root} do
      {:ok, _} = Repositories.create_repository(scope, %{name: "site"})
      login = scope.user.login
      expected = Path.join([root, login, "site.git"])

      assert {:ok, ^expected} = Repositories.authorize(scope.user, login, "site", :write)
      assert {:ok, ^expected} = Repositories.authorize(scope.user, login, "site", :read)
    end

    test "a stranger gets not_found for a repository that does not exist", %{scope: scope} do
      assert {:error, :not_found} =
               Repositories.authorize(scope.user, scope.user.login, "missing", :read)
    end

    test "a private repository is invisible to everyone else", %{scope: scope} do
      {:ok, _} = Repositories.create_repository(scope, %{name: "site"})
      stranger = user_scope_fixture().user

      assert {:error, :forbidden} =
               Repositories.authorize(stranger, scope.user.login, "site", :read)

      assert {:error, :forbidden} =
               Repositories.authorize(stranger, scope.user.login, "site", :write)
    end

    test "a public repository may be read by anyone but written only by its owner", %{
      scope: scope
    } do
      {:ok, _} = Repositories.create_repository(scope, %{name: "open", visibility: :public})
      stranger = user_scope_fixture().user

      assert {:ok, _} = Repositories.authorize(stranger, scope.user.login, "open", :read)

      assert {:error, :forbidden} =
               Repositories.authorize(stranger, scope.user.login, "open", :write)
    end
  end
end
