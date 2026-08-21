defmodule Githerb.GitCommandTest do
  use ExUnit.Case, async: true

  alias Githerb.GitCommand

  describe "accepted services" do
    test "upload-pack serves clone, fetch and pull, and is a read" do
      assert {:ok, %GitCommand{service: "upload-pack", mode: :read, repo: "priv/repos/x.git"}} =
               GitCommand.parse("git-upload-pack '/x.git'")
    end

    test "receive-pack serves push, and is a write" do
      assert {:ok, %GitCommand{service: "receive-pack", mode: :write, repo: "priv/repos/x.git"}} =
               GitCommand.parse("git-receive-pack '/x.git'")
    end

    test "upload-archive serves git archive --remote, and is a read" do
      assert {:ok, %GitCommand{service: "upload-archive", mode: :read, repo: "priv/repos/x.git"}} =
               GitCommand.parse("git-upload-archive '/x.git'")
    end

    test "the client may override the command name with the spaced form" do
      assert {:ok, %GitCommand{service: "upload-pack", mode: :read}} =
               GitCommand.parse("git upload-pack '/x.git'")

      assert {:ok, %GitCommand{service: "receive-pack", mode: :write}} =
               GitCommand.parse("git receive-pack '/x.git'")
    end
  end

  describe "path forms the client sends" do
    test "absolute, coming from an ssh:// URL" do
      assert {:ok, %GitCommand{repo: "priv/repos/project.git"}} =
               GitCommand.parse("git-upload-pack '/project.git'")
    end

    test "relative, coming from the scp form user@host:project.git" do
      assert {:ok, %GitCommand{repo: "priv/repos/project.git"}} =
               GitCommand.parse("git-upload-pack 'project.git'")
    end

    test "tilde with a user, ssh://host/~alice/project.git" do
      assert {:ok, %GitCommand{repo: "priv/repos/project.git"}} =
               GitCommand.parse("git-upload-pack '~alice/project.git'")
    end

    test "bare tilde, ssh://host/~/project.git" do
      assert {:ok, %GitCommand{repo: "priv/repos/project.git"}} =
               GitCommand.parse("git-upload-pack '~/project.git'")
    end

    test "unquoted, which is what you type by hand over ssh" do
      assert {:ok, %GitCommand{repo: "priv/repos/project.git"}} =
               GitCommand.parse("git-upload-pack project.git")
    end

    test "space inside the path, protected by the quotes" do
      assert {:ok, %GitCommand{repo: "priv/repos/my repo.git"}} =
               GitCommand.parse("git-upload-pack '/my repo.git'")
    end

    test "embedded single quote, which git escapes as '\\''" do
      assert {:ok, %GitCommand{repo: "priv/repos/it's.git"}} =
               GitCommand.parse("git-upload-pack '/it'\\''s.git'")
    end

    test "without the .git suffix" do
      assert {:ok, %GitCommand{repo: "priv/repos/project"}} =
               GitCommand.parse("git-upload-pack '/project'")
    end
  end

  describe "rejections" do
    test "any other git subcommand is rejected" do
      assert {:error, :unknown_service} = GitCommand.parse("gc '/x.git'")
      assert {:error, :unknown_service} = GitCommand.parse("git-daemon '/x.git'")
      assert {:error, :unknown_service} = GitCommand.parse("git-config '/x.git'")
      assert {:error, :unknown_service} = GitCommand.parse("git gc '/x.git'")
    end

    test "command with no path" do
      assert {:error, :malformed} = GitCommand.parse("git-upload-pack")
    end

    test "empty command" do
      assert {:error, :malformed} = GitCommand.parse("")
    end

    test "quote that opens and never closes" do
      assert {:error, :malformed} = GitCommand.parse("git-upload-pack '/x.git")
    end

    test "nested path is not supported yet" do
      assert {:error, :nested_path} = GitCommand.parse("git-upload-pack '/team/project.git'")
    end

    test "directory traversal lands on the same rejection as nesting" do
      assert {:error, :nested_path} = GitCommand.parse("git-upload-pack '../../etc/passwd'")
      assert {:error, :nested_path} = GitCommand.parse("git-upload-pack '/../../etc/passwd'")
    end

    test "path that leaves no name behind" do
      assert {:error, :invalid_path} = GitCommand.parse("git-upload-pack '/'")
      assert {:error, :invalid_path} = GitCommand.parse("git-upload-pack ''")
      assert {:error, :invalid_path} = GitCommand.parse("git-upload-pack '/.'")
      assert {:error, :invalid_path} = GitCommand.parse("git-upload-pack '/..'")
    end
  end
end
