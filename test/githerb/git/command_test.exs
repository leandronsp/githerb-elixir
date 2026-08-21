defmodule Githerb.Git.CommandTest do
  use ExUnit.Case, async: true

  alias Githerb.Git.Command

  describe "accepted services" do
    test "upload-pack serves clone, fetch and pull, and is a read" do
      assert {:ok, %Command{service: "upload-pack", mode: :read, owner: "alice", name: "site"}} =
               Command.parse("git-upload-pack '/alice/site.git'")
    end

    test "receive-pack serves push, and is a write" do
      assert {:ok, %Command{service: "receive-pack", mode: :write}} =
               Command.parse("git-receive-pack '/alice/site.git'")
    end

    test "upload-archive serves git archive --remote, and is a read" do
      assert {:ok, %Command{service: "upload-archive", mode: :read}} =
               Command.parse("git-upload-archive '/alice/site.git'")
    end

    test "the client may override the command name with the spaced form" do
      assert {:ok, %Command{service: "upload-pack"}} =
               Command.parse("git upload-pack '/alice/site.git'")
    end
  end

  describe "path forms the client sends" do
    test "absolute, from an ssh:// URL" do
      assert {:ok, %Command{owner: "alice", name: "site"}} =
               Command.parse("git-upload-pack '/alice/site.git'")
    end

    test "relative, from the scp form git@host:alice/site.git" do
      assert {:ok, %Command{owner: "alice", name: "site"}} =
               Command.parse("git-upload-pack 'alice/site.git'")
    end

    test "tilde, where the tilde names the owner" do
      assert {:ok, %Command{owner: "alice", name: "site"}} =
               Command.parse("git-upload-pack '~alice/site.git'")
    end

    test "without the .git suffix" do
      assert {:ok, %Command{owner: "alice", name: "site"}} =
               Command.parse("git-upload-pack '/alice/site'")
    end

    test "unquoted, which is what you type by hand over ssh" do
      assert {:ok, %Command{owner: "alice", name: "site"}} =
               Command.parse("git-upload-pack alice/site.git")
    end

    test "uppercase is folded, since logins and names are case insensitive" do
      assert {:ok, %Command{owner: "alice", name: "site"}} =
               Command.parse("git-upload-pack '/Alice/Site.git'")
    end

    test "dots and dashes inside a name survive" do
      assert {:ok, %Command{name: "my-site.old"}} =
               Command.parse("git-upload-pack '/alice/my-site.old.git'")
    end
  end

  describe "rejections" do
    test "any other git subcommand" do
      assert {:error, :unknown_service} = Command.parse("gc '/alice/site.git'")
      assert {:error, :unknown_service} = Command.parse("git-daemon '/alice/site.git'")
      assert {:error, :unknown_service} = Command.parse("git gc '/alice/site.git'")
    end

    test "no path, and no command at all" do
      assert {:error, :malformed} = Command.parse("git-upload-pack")
      assert {:error, :malformed} = Command.parse("")
    end

    test "a quote that opens and never closes" do
      assert {:error, :malformed} = Command.parse("git-upload-pack '/alice/site.git")
    end

    test "a path that is not exactly owner and name" do
      assert {:error, :invalid_path} = Command.parse("git-upload-pack '/site.git'")
      assert {:error, :invalid_path} = Command.parse("git-upload-pack '/a/b/c.git'")
      assert {:error, :invalid_path} = Command.parse("git-upload-pack '/'")
      assert {:error, :invalid_path} = Command.parse("git-upload-pack ''")
    end

    test "traversal, and anything else a path should never carry" do
      assert {:error, :invalid_path} = Command.parse("git-upload-pack '../../etc/passwd'")
      assert {:error, :invalid_path} = Command.parse("git-upload-pack '/alice/../../etc'")
      assert {:error, :invalid_path} = Command.parse("git-upload-pack '/alice/.ssh'")
      assert {:error, :invalid_path} = Command.parse("git-upload-pack '/alice/-flag'")
    end
  end
end
