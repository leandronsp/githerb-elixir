defmodule App.Repo do
  @moduledoc """
  Um processo por repositório, criado sob demanda.

  Ele não executa git, dá senha. Quem executa é o canal SSH, que já é dono da
  `Port` e não pode delegar isso sem fazer cada byte do packfile saltar um
  processo a mais. Então dois pushes no mesmo repositório viram fila aqui, em vez
  de disputa no lockfile do git.

  A senha é monitorada: um canal que morre no meio do push libera o repositório,
  senão o `release` nunca chegaria e a fila travava para sempre.
  """

  use GenServer, restart: :temporary

  def start_link(name), do: GenServer.start_link(__MODULE__, name, name: via(name))

  @doc "Bloqueia até o repositório estar livre. Sem timeout, por decisão."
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
