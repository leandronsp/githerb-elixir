defmodule App.Repo do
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

  def start_link(name), do: GenServer.start_link(__MODULE__, name, name: via(name))

  @doc "Blocks until the repository is free. No timeout, by decision."
  def acquire(name) do
    DynamicSupervisor.start_child(App.RepoSupervisor, {__MODULE__, name})
    GenServer.call(via(name), :acquire, :infinity)
  end

  def release(name), do: GenServer.cast(via(name), :release)

  defp via(name), do: {:via, Registry, {App.RepoRegistry, name}}

  @impl true
  def init(_name), do: {:ok, %{holder: nil, waiting: :queue.new()}}

  @impl true
  def handle_call(:acquire, {pid, _tag}, %{holder: nil} = state),
    do: {:reply, :ok, %{state | holder: Process.monitor(pid)}}

  def handle_call(:acquire, from, state),
    do: {:noreply, %{state | waiting: :queue.in(from, state.waiting)}}

  @impl true
  def handle_cast(:release, %{holder: nil} = state), do: {:noreply, state}

  def handle_cast(:release, %{holder: reference} = state) do
    Process.demonitor(reference, [:flush])
    {:noreply, grant(%{state | holder: nil})}
  end

  @impl true
  def handle_info({:DOWN, reference, :process, _pid, _reason}, %{holder: reference} = state),
    do: {:noreply, grant(%{state | holder: nil})}

  def handle_info(_message, state), do: {:noreply, state}

  defp grant(state) do
    case :queue.out(state.waiting) do
      {{:value, {pid, _tag} = from}, waiting} ->
        GenServer.reply(from, :ok)
        %{state | holder: Process.monitor(pid), waiting: waiting}

      {:empty, _waiting} ->
        state
    end
  end
end
