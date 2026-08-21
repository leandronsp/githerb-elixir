defmodule Githerb.Git.LockTest do
  use ExUnit.Case, async: true

  alias Githerb.Events
  alias Githerb.Git.Lock

  setup do
    {:ok, repo: "priv/repos/test-#{System.unique_integer([:positive])}.git"}
  end

  test "the first token is handed out right away", %{repo: repo} do
    assert :ok = Lock.acquire(repo)
  end

  test "the second one waits for the first release", %{repo: repo} do
    :ok = Lock.acquire(repo)
    parent = self()

    task =
      Task.async(fn ->
        :ok = Lock.acquire(repo)
        send(parent, :entered)
      end)

    refute_receive :entered, 200
    Lock.release(repo)
    assert_receive :entered, 1_000

    Task.await(task)
  end

  test "the queue honours arrival order", %{repo: repo} do
    :ok = Lock.acquire(repo)
    parent = self()

    tasks =
      for id <- 1..3 do
        task =
          Task.async(fn ->
            :ok = Lock.acquire(repo)
            send(parent, {:turn, id})
            Lock.release(repo)
          end)

        # Without the pause, the order they enter the queue is the order the
        # scheduler happens to run the tasks, and the test would measure that
        # instead of the queue.
        Process.sleep(50)
        task
      end

    Lock.release(repo)

    # assert_receive matches anywhere in the mailbox, so it cannot assert order.
    # Here each message is read one at a time, in the order it arrived.
    arrival =
      Enum.map(1..3, fn _ ->
        receive do
          {:turn, id} -> id
        after
          1_000 -> :timeout
        end
      end)

    assert [1, 2, 3] == arrival

    Enum.each(tasks, &Task.await/1)
  end

  test "when the holder dies without releasing, the token comes back", %{repo: repo} do
    parent = self()

    holder =
      spawn(fn ->
        :ok = Lock.acquire(repo)
        send(parent, :acquired)
        Process.sleep(:infinity)
      end)

    assert_receive :acquired, 1_000
    refute_receive :never, 100

    Process.exit(holder, :kill)

    assert :ok = Lock.acquire(repo)
  end

  test "different repositories do not block each other", %{repo: repo} do
    :ok = Lock.acquire(repo)
    assert :ok = Lock.acquire(repo <> ".other")
  end

  test "the queue lifecycle is broadcast", %{repo: repo} do
    :ok = Events.subscribe(:repos)
    parent = self()

    :ok = Lock.acquire(repo)
    assert_receive {Events, {:granted, ^repo}}, 1_000

    task =
      Task.async(fn ->
        :ok = Lock.acquire(repo)
        send(parent, :entered)
        Lock.release(repo)
      end)

    assert_receive {Events, {:queued, ^repo, 1}}, 1_000

    Lock.release(repo)
    assert_receive {Events, {:released, ^repo}}, 1_000
    assert_receive {Events, {:granted, ^repo}}, 1_000
    assert_receive :entered, 1_000

    Task.await(task)
  end

  test "a holder that dies broadcasts the release", %{repo: repo} do
    :ok = Events.subscribe(:repos)
    parent = self()

    holder =
      spawn(fn ->
        :ok = Lock.acquire(repo)
        send(parent, :acquired)
        Process.sleep(:infinity)
      end)

    assert_receive :acquired, 1_000
    Process.exit(holder, :kill)

    assert_receive {Events, {:released, ^repo}}, 1_000
  end
end
