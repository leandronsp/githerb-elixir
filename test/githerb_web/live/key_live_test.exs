defmodule GitherbWeb.KeyLiveTest do
  use GitherbWeb.ConnCase, async: true

  import Githerb.AccountsFixtures
  import Phoenix.LiveViewTest

  alias Githerb.Accounts

  @ed25519 "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIDrdYDzlbit81ByDx1wGDsQkC8hEBgK7x9PFUE4eCAk alice@laptop"
  @fingerprint "SHA256:wWegGQNzVp5FM6Mk/OOHa2QBk+t+o/ti2X4XJYINNvQ"

  setup %{conn: conn} do
    user = user_fixture()
    %{conn: log_in_user(conn, user), user: user}
  end

  test "warns when nothing can push yet", %{conn: conn} do
    {:ok, _lv, html} = live(conn, ~p"/settings/keys")
    assert html =~ "No keys yet"
  end

  test "adding a key shows its fingerprint", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/settings/keys")

    html = lv |> form("#new_key", ssh_key: %{body: @ed25519}) |> render_submit()

    assert html =~ @fingerprint
    assert html =~ "alice@laptop"
  end

  test "a private key pasted by mistake is named as such", %{conn: conn} do
    {:ok, lv, _html} = live(conn, ~p"/settings/keys")

    html =
      lv
      |> form("#new_key", ssh_key: %{body: "-----BEGIN OPENSSH PRIVATE KEY-----\nxx\n"})
      |> render_submit()

    assert html =~ "is a private key, paste the .pub one"
  end

  test "removing a key takes it out of the list", %{conn: conn, user: user} do
    {:ok, key} = Accounts.add_ssh_key(user_scope_fixture(user), %{body: @ed25519})

    {:ok, lv, html} = live(conn, ~p"/settings/keys")
    assert html =~ @fingerprint

    html = lv |> element("#key-#{key.id} button") |> render_click()
    refute html =~ @fingerprint
    assert html =~ "No keys yet"
  end
end
