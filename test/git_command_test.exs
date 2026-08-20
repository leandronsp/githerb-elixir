defmodule App.GitCommandTest do
  use ExUnit.Case, async: true

  alias App.GitCommand

  describe "serviços aceitos" do
    test "upload-pack serve clone, fetch e pull, e é leitura" do
      assert {:ok, %{service: "upload-pack", mode: :read, repo: "priv/repos/x.git"}} =
               GitCommand.parse("git-upload-pack '/x.git'")
    end

    test "receive-pack serve push, e é escrita" do
      assert {:ok, %{service: "receive-pack", mode: :write, repo: "priv/repos/x.git"}} =
               GitCommand.parse("git-receive-pack '/x.git'")
    end

    test "upload-archive serve git archive --remote, e é leitura" do
      assert {:ok, %{service: "upload-archive", mode: :read, repo: "priv/repos/x.git"}} =
               GitCommand.parse("git-upload-archive '/x.git'")
    end

    test "o cliente pode trocar o nome do comando pela forma com espaço" do
      assert {:ok, %{service: "upload-pack", mode: :read}} =
               GitCommand.parse("git upload-pack '/x.git'")

      assert {:ok, %{service: "receive-pack", mode: :write}} =
               GitCommand.parse("git receive-pack '/x.git'")
    end
  end

  describe "formas de path que o cliente manda" do
    test "absoluto, vindo de uma URL ssh://" do
      assert {:ok, %{repo: "priv/repos/project.git"}} =
               GitCommand.parse("git-upload-pack '/project.git'")
    end

    test "relativo, vindo da forma scp user@host:project.git" do
      assert {:ok, %{repo: "priv/repos/project.git"}} =
               GitCommand.parse("git-upload-pack 'project.git'")
    end

    test "til com usuário, ssh://host/~alice/project.git" do
      assert {:ok, %{repo: "priv/repos/project.git"}} =
               GitCommand.parse("git-upload-pack '~alice/project.git'")
    end

    test "til sozinho, ssh://host/~/project.git" do
      assert {:ok, %{repo: "priv/repos/project.git"}} =
               GitCommand.parse("git-upload-pack '~/project.git'")
    end

    test "sem aspas, que é o que se digita à mão no ssh" do
      assert {:ok, %{repo: "priv/repos/project.git"}} =
               GitCommand.parse("git-upload-pack project.git")
    end

    test "espaço dentro do path, protegido pelas aspas" do
      assert {:ok, %{repo: "priv/repos/meu repo.git"}} =
               GitCommand.parse("git-upload-pack '/meu repo.git'")
    end

    test "aspa simples embutida, que o git escapa como '\\''" do
      assert {:ok, %{repo: "priv/repos/it's.git"}} =
               GitCommand.parse("git-upload-pack '/it'\\''s.git'")
    end

    test "sem sufixo .git" do
      assert {:ok, %{repo: "priv/repos/project"}} =
               GitCommand.parse("git-upload-pack '/project'")
    end
  end

  describe "recusas" do
    test "qualquer outro subcomando do git é recusado" do
      assert {:error, :unknown_service} = GitCommand.parse("gc '/x.git'")
      assert {:error, :unknown_service} = GitCommand.parse("git-daemon '/x.git'")
      assert {:error, :unknown_service} = GitCommand.parse("git-config '/x.git'")
      assert {:error, :unknown_service} = GitCommand.parse("git gc '/x.git'")
    end

    test "comando sem path" do
      assert {:error, :malformed} = GitCommand.parse("git-upload-pack")
    end

    test "comando vazio" do
      assert {:error, :malformed} = GitCommand.parse("")
    end

    test "aspa que abre e não fecha" do
      assert {:error, :malformed} = GitCommand.parse("git-upload-pack '/x.git")
    end

    test "path aninhado ainda não é suportado" do
      assert {:error, :nested_path} = GitCommand.parse("git-upload-pack '/time/project.git'")
    end

    test "travessia de diretório cai na mesma recusa do aninhado" do
      assert {:error, :nested_path} = GitCommand.parse("git-upload-pack '../../etc/passwd'")
      assert {:error, :nested_path} = GitCommand.parse("git-upload-pack '/../../etc/passwd'")
    end

    test "path que não sobra nome nenhum" do
      assert {:error, :invalid_path} = GitCommand.parse("git-upload-pack '/'")
      assert {:error, :invalid_path} = GitCommand.parse("git-upload-pack ''")
      assert {:error, :invalid_path} = GitCommand.parse("git-upload-pack '/.'")
      assert {:error, :invalid_path} = GitCommand.parse("git-upload-pack '/..'")
    end
  end
end
