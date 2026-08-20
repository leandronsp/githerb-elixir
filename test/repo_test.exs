defmodule App.RepoTest do
  use ExUnit.Case, async: true

  alias App.Repo

  setup do
    {:ok, repo: "priv/repos/test-#{System.unique_integer([:positive])}.git"}
  end

  test "a primeira senha sai na hora", %{repo: repo} do
    assert :ok = Repo.acquire(repo)
  end

  test "a segunda espera o release da primeira", %{repo: repo} do
    :ok = Repo.acquire(repo)
    parent = self()

    task =
      Task.async(fn ->
        :ok = Repo.acquire(repo)
        send(parent, :entrou)
      end)

    refute_receive :entrou, 200
    Repo.release(repo)
    assert_receive :entrou, 1_000

    Task.await(task)
  end

  test "a fila respeita a ordem de chegada", %{repo: repo} do
    :ok = Repo.acquire(repo)
    parent = self()

    tasks =
      for id <- 1..3 do
        task =
          Task.async(fn ->
            :ok = Repo.acquire(repo)
            send(parent, {:vez, id})
            Repo.release(repo)
          end)

        # Sem a pausa a ordem de entrada na fila é a ordem em que o escalonador
        # roda as tasks, e o teste passaria a medir isso em vez da fila.
        Process.sleep(50)
        task
      end

    Repo.release(repo)

    # assert_receive casa em qualquer posicao da caixa postal, entao nao serve
    # para ordem. Aqui a chegada e lida uma a uma, na ordem em que chegou.
    chegada =
      Enum.map(1..3, fn _ ->
        receive do
          {:vez, id} -> id
        after
          1_000 -> :timeout
        end
      end)

    assert [1, 2, 3] == chegada

    Enum.each(tasks, &Task.await/1)
  end

  test "se o dono morre sem soltar, a senha volta", %{repo: repo} do
    parent = self()

    holder =
      spawn(fn ->
        :ok = Repo.acquire(repo)
        send(parent, :peguei)
        Process.sleep(:infinity)
      end)

    assert_receive :peguei, 1_000
    refute_receive :nunca, 100

    Process.exit(holder, :kill)

    assert :ok = Repo.acquire(repo)
  end

  test "repositorios diferentes nao se bloqueiam", %{repo: repo} do
    :ok = Repo.acquire(repo)
    assert :ok = Repo.acquire(repo <> ".outro")
  end
end
