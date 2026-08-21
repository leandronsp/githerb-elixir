defmodule Githerb.Accounts.SSHKeysTest do
  use Githerb.DataCase, async: true

  import Githerb.AccountsFixtures

  alias Githerb.Accounts

  @ed25519 "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIIDrdYDzlbit81ByDx1wGDsQkC8hEBgK7x9PFUE4eCAk alice@laptop"
  @fingerprint "SHA256:wWegGQNzVp5FM6Mk/OOHa2QBk+t+o/ti2X4XJYINNvQ"
  @ecdsa "ecdsa-sha2-nistp256 AAAAE2VjZHNhLXNoYTItbmlzdHAyNTYAAAAIbmlzdHAyNTYAAABBBG902MbLUHeh8wYg1IX76tnLQuyPYwXJcLVMuX0YKWNgsg8dci/YMmjc2mXf9bosYxq0FCCHdtAx+X7hZll5K+M= bob@desktop"

  describe "add_ssh_key/2" do
    test "stores the algorithm, the fingerprint and a body without the comment" do
      scope = user_scope_fixture()

      assert {:ok, key} = Accounts.add_ssh_key(scope, %{body: @ed25519})
      assert key.algorithm == "ssh-ed25519"
      assert key.fingerprint == @fingerprint
      refute String.contains?(key.body, "alice@laptop")
    end

    test "the comment becomes the title when none is given" do
      scope = user_scope_fixture()

      assert {:ok, key} = Accounts.add_ssh_key(scope, %{body: @ed25519})
      assert key.title == "alice@laptop"
    end

    test "an explicit title wins over the comment" do
      scope = user_scope_fixture()

      assert {:ok, key} = Accounts.add_ssh_key(scope, %{body: @ed25519, title: "work laptop"})
      assert key.title == "work laptop"
    end

    test "a key with no comment and no title is refused" do
      scope = user_scope_fixture()
      body = @ed25519 |> String.split(" ") |> Enum.take(2) |> Enum.join(" ")

      assert {:error, changeset} = Accounts.add_ssh_key(scope, %{body: body})
      assert "give this key a name" in errors_on(changeset).title
    end

    test "something that is not a key is refused with a readable reason" do
      scope = user_scope_fixture()

      assert {:error, changeset} = Accounts.add_ssh_key(scope, %{body: "hello there"})
      assert "does not look like an SSH public key" in errors_on(changeset).body
    end

    test "a pasted private key says so" do
      scope = user_scope_fixture()
      body = "-----BEGIN OPENSSH PRIVATE KEY-----\nabc\n-----END OPENSSH PRIVATE KEY-----"

      assert {:error, changeset} = Accounts.add_ssh_key(scope, %{body: body})
      assert "is a private key, paste the .pub one" in errors_on(changeset).body
    end

    test "the same key twice on one account is refused" do
      scope = user_scope_fixture()

      assert {:ok, _} = Accounts.add_ssh_key(scope, %{body: @ed25519})
      assert {:error, changeset} = Accounts.add_ssh_key(scope, %{body: @ed25519})
      assert "is already registered" in errors_on(changeset).fingerprint
    end

    test "a key already on another account is refused, so a connection is never ambiguous" do
      assert {:ok, _} = Accounts.add_ssh_key(user_scope_fixture(), %{body: @ed25519})

      assert {:error, changeset} = Accounts.add_ssh_key(user_scope_fixture(), %{body: @ed25519})
      assert "is already registered" in errors_on(changeset).fingerprint
    end
  end

  describe "list_ssh_keys/1" do
    test "returns only the keys of the scope" do
      mine = user_scope_fixture()
      theirs = user_scope_fixture()

      assert {:ok, key} = Accounts.add_ssh_key(mine, %{body: @ed25519})
      assert {:ok, _} = Accounts.add_ssh_key(theirs, %{body: @ecdsa})

      assert Enum.map(Accounts.list_ssh_keys(mine), & &1.id) == [key.id]
    end
  end

  describe "delete_ssh_key/2" do
    test "removes my own key" do
      scope = user_scope_fixture()
      {:ok, key} = Accounts.add_ssh_key(scope, %{body: @ed25519})

      assert {:ok, _} = Accounts.delete_ssh_key(scope, key.id)
      assert Accounts.list_ssh_keys(scope) == []
    end

    test "refuses to remove someone else's" do
      mine = user_scope_fixture()
      theirs = user_scope_fixture()
      {:ok, key} = Accounts.add_ssh_key(theirs, %{body: @ed25519})

      assert {:error, :not_found} = Accounts.delete_ssh_key(mine, key.id)
      assert length(Accounts.list_ssh_keys(theirs)) == 1
    end
  end

  describe "get_user_by_ssh_fingerprint/1" do
    test "finds the owner of a registered key" do
      scope = user_scope_fixture()
      {:ok, _} = Accounts.add_ssh_key(scope, %{body: @ed25519})

      assert %{id: id} = Accounts.get_user_by_ssh_fingerprint(@fingerprint)
      assert id == scope.user.id
    end

    test "returns nil for a key nobody registered" do
      assert Accounts.get_user_by_ssh_fingerprint("SHA256:nope") == nil
    end
  end
end
