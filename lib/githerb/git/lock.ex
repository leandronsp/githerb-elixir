defmodule Githerb.Git.Lock do
  @moduledoc """
  One process per repository, started on demand.

  It does not run git, it hands out a token. The SSH channel is the one that
  runs it, because the channel already owns the `Port` and cannot delegate that
  without making every byte of the packfile hop through one more process. So two
  pushes to the same repository queue up here instead of racing on git's
  lockfile.

  The token is monitored: a channel that dies mid-push frees the repository,
  otherwise `release` would never arrive and the queue would stall forever.
  """

  use GenServer, restart: :temporary

  alias Githerb.Events

  @typedoc "The repository path under priv/repos, which is also the registry key."
  @type repo :: String.t()

  @typep state :: %{
           repo: repo(),
           holder: reference() | nil,
           waiting: :queue.queue(GenServer.from())
         }

  @spec start_link(repo()) :: GenServer.on_start()
  def start_link(repo), do: GenServer.start_link(__MODULE__, repo, name: via(repo))

  @doc "Blocks until the repository is free. No timeout, by decision."
  @spec acquire(repo()) :: :ok
  def acquire(repo) do
    # Already started is the common case and carries no information we act on.
    _ = DynamicSupervisor.start_child(Githerb.Git.LockSupervisor, {__MODULE__, repo})
    GenServer.call(via(repo), :acquire, :infinity)
  end

  @spec release(repo()) :: :ok
  def release(repo), do: GenServer.cast(via(repo), :release)

  @spec via(repo()) :: {:via, Registry, {Githerb.Git.LockRegistry, repo()}}
  defp via(repo), do: {:via, Registry, {Githerb.Git.LockRegistry, repo}}

  @impl true
  def init(repo), do: {:ok, %{repo: repo, holder: nil, waiting: :queue.new()}}

  @impl true
  def handle_call(:acquire, {pid, _tag}, %{holder: nil} = state) do
    :ok = Events.broadcast(:repos, {:granted, state.repo})
    {:reply, :ok, %{state | holder: Process.monitor(pid)}}
  end

  def handle_call(:acquire, from, state) do
    waiting = :queue.in(from, state.waiting)
    :ok = Events.broadcast(:repos, {:queued, state.repo, :queue.len(waiting)})
    {:noreply, %{state | waiting: waiting}}
  end

  @impl true
  def handle_cast(:release, %{holder: nil} = state), do: {:noreply, state}

  def handle_cast(:release, %{holder: reference} = state) do
    _ = Process.demonitor(reference, [:flush])
    :ok = Events.broadcast(:repos, {:released, state.repo})
    {:noreply, grant(%{state | holder: nil})}
  end

  @impl true
  def handle_info({:DOWN, reference, :process, _pid, _reason}, %{holder: reference} = state) do
    :ok = Events.broadcast(:repos, {:released, state.repo})
    {:noreply, grant(%{state | holder: nil})}
  end

  def handle_info(_message, state), do: {:noreply, state}

  @spec grant(state()) :: state()
  defp grant(state) do
    case :queue.out(state.waiting) do
      {{:value, {pid, _tag} = from}, waiting} ->
        GenServer.reply(from, :ok)
        :ok = Events.broadcast(:repos, {:granted, state.repo})
        %{state | holder: Process.monitor(pid), waiting: waiting}

      {:empty, _waiting} ->
        state
    end
  end
end
