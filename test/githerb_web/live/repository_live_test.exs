defmodule GitherbWeb.RepositoryLiveTest do
  use GitherbWeb.ConnCase, async: false

  import Githerb.AccountsFixtures
  import Phoenix.LiveViewTest

  alias Githerb.Repositories

  setup %{conn: conn} do
    root = Path.join(System.tmp_dir!(), "web-repos-#{System.unique_integer([:positive])}")
    Application.put_env(:githerb, :repos_root, root)

    on_exit(fn ->
      _ = File.rm_rf(root)
      Application.delete_env(:githerb, :repos_root)
    end)

    user = user_fixture()
    %{conn: log_in_user(conn, user), user: user, root: root}
  end

  describe "the list" do
    test "says what to do when there is nothing yet", %{conn: conn} do
      {:ok, _lv, html} = live(conn, ~p"/repositories")
      assert html =~ "Nothing here yet"
    end

    test "shows owner/name for each repository", %{conn: conn, user: user} do
      {:ok, _} = Repositories.create_repository(user_scope_fixture(user), %{name: "site"})

      {:ok, _lv, html} = live(conn, ~p"/repositories")
      assert html =~ "#{user.login}/site"
    end

    test "never shows someone else's", %{conn: conn} do
      {:ok, _} = Repositories.create_repository(user_scope_fixture(), %{name: "secret"})

      {:ok, _lv, html} = live(conn, ~p"/repositories")
      refute html =~ "secret"
    end
  end

  describe "creating one" do
    test "lands on the repository page and writes it to disk", %{
      conn: conn,
      user: user,
      root: root
    } do
      {:ok, lv, _html} = live(conn, ~p"/repositories")

      assert {:ok, _show, html} =
               lv
               |> form("#new_repository", repository: %{name: "site", visibility: "private"})
               |> render_submit()
               |> follow_redirect(conn, ~p"/repositories/site")

      assert html =~ "#{user.login}/site"
      assert File.dir?(Path.join([root, user.login, "site.git"]))
    end

    test "shows why a bad name was refused, without redirecting", %{conn: conn} do
      {:ok, lv, _html} = live(conn, ~p"/repositories")

      html = lv |> form("#new_repository", repository: %{name: "a b c"}) |> render_submit()
      assert html =~ "may start with a letter or digit"
    end
  end

  describe "the repository page" do
    test "hands over a remote that can be pasted", %{conn: conn, user: user} do
      {:ok, _} = Repositories.create_repository(user_scope_fixture(user), %{name: "site"})

      {:ok, _lv, html} = live(conn, ~p"/repositories/site")

      assert html =~ "ssh://git@localhost:2222/#{user.login}/site.git"
      assert html =~ "git remote add origin"
      assert html =~ "git push -u origin main"
      assert html =~ "git clone"
      # ~H does not process escapes, so a literal \n in an attribute string
      # reaches the page as two characters instead of a line break.
      assert html =~ "git pull\ngit push"
    end

    test "sends you back when the repository is not yours", %{conn: conn} do
      {:ok, _} = Repositories.create_repository(user_scope_fixture(), %{name: "secret"})

      assert {:error, {:live_redirect, %{to: "/repositories"}}} =
               live(conn, ~p"/repositories/secret")
    end
  end
end
