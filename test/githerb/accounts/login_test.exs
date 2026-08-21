defmodule Githerb.Accounts.LoginTest do
  use Githerb.DataCase, async: true

  import Githerb.AccountsFixtures

  alias Githerb.Accounts

  defp register(login) do
    Accounts.register_user(%{email: unique_user_email(), login: login})
  end

  describe "the login a user picks" do
    test "letters, digits and dashes are fine" do
      assert {:ok, user} = register("alice-dev2")
      assert user.login == "alice-dev2"
    end

    test "it is stored and compared without case" do
      assert {:ok, _} = register("Alice")
      assert {:error, changeset} = register("alice")
      assert "has already been taken" in errors_on(changeset).login
    end

    test "two letters is the shortest allowed" do
      assert {:ok, _} = register("ab")
      assert {:error, changeset} = register("a")
      assert errors_on(changeset).login != []
    end

    test "it refuses what would not survive a URL or a shell" do
      for bad <- ["Alice Cooper", "alice_dev", "-alice", "alice-", "ali--ce", "ali/ce", "ção"] do
        assert {:error, changeset} = register(bad), "expected #{inspect(bad)} to be refused"
        assert Map.has_key?(errors_on(changeset), :login)
      end
    end

    test "it refuses names the router already owns" do
      for reserved <- ["users", "dev", "assets", "new", "settings"] do
        assert {:error, changeset} = register(reserved)
        assert "is reserved" in errors_on(changeset).login
      end
    end

    test "it is required" do
      assert {:error, changeset} = Accounts.register_user(%{email: unique_user_email()})
      assert "can't be blank" in errors_on(changeset).login
    end
  end
end
