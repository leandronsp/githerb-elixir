defmodule App.SSHChannel do
  @moduledoc """
  One process per SSH channel. Transport only.

  It parses nothing and decides nothing: `App.GitCommand` says what the client
  asked for, `App.Lock` says when it may run, and this process owns the `Port`
  and moves bytes between it and the channel.

  The catch-all `handle_msg/2` clause is load bearing. The channel runs with
  `trap_exit` on, so every `Port` it opens delivers an `{:EXIT, port, :normal}`
  to the mailbox, and OTP answers an uncaught `function_clause` there by closing
  the connection with no log at all.
  """

  @behaviour :ssh_server_channel

  alias App.Events
  alias App.GitCommand

  @typep state :: %{
           channel: :ssh.channel_id() | nil,
           connection: :ssh.connection_ref() | nil,
           port: port() | nil,
           guard: App.Lock.repo() | nil,
           repo: App.Lock.repo() | nil,
           service: String.t() | nil
         }

  @impl true
  def init(_opts) do
    {:ok, %{channel: nil, connection: nil, port: nil, guard: nil, repo: nil, service: nil}}
  end

  @impl true
  def handle_msg({:ssh_channel_up, channel, connection}, state) do
    {:ok, %{state | channel: channel, connection: connection}}
  end

  def handle_msg({port, {:data, data}}, %{port: port} = state) do
    _ = :ssh_connection.send(state.connection, state.channel, data)
    {:ok, state}
  end

  def handle_msg({port, {:exit_status, code}}, %{port: port} = state) do
    :ok = release(state.guard)
    :ok = Events.broadcast(:repos, {:finished, state.repo, state.service, code})
    _ = :ssh_connection.send_eof(state.connection, state.channel)
    _ = :ssh_connection.exit_status(state.connection, state.channel, code)
    {:stop, state.channel, state}
  end

  def handle_msg(_message, state), do: {:ok, state}

  @impl true
  def handle_ssh_msg({:ssh_cm, connection, {:exec, channel, want_reply, command}}, state) do
    _ = :ssh_connection.reply_request(connection, want_reply, :success, channel)

    case GitCommand.parse(to_string(command)) do
      {:ok, %GitCommand{service: service, mode: mode, repo: repo}} ->
        {:ok,
         %{
           state
           | port: run_git(service, repo),
             guard: guard(mode, repo),
             repo: repo,
             service: service
         }}

      {:error, reason} ->
        deny(connection, channel, reason, state)
    end
  end

  def handle_ssh_msg({:ssh_cm, _connection, {:data, _channel, 0, data}}, state) do
    _ = Port.command(state.port, data)
    {:ok, state}
  end

  def handle_ssh_msg({:ssh_cm, _connection, _message}, state), do: {:ok, state}

  @impl true
  def terminate(_reason, _state), do: :ok

  @spec guard(GitCommand.mode(), App.Lock.repo()) :: App.Lock.repo() | nil
  defp guard(:write, repo) do
    :ok = App.Lock.acquire(repo)
    repo
  end

  defp guard(:read, _repo), do: nil

  @spec release(App.Lock.repo() | nil) :: :ok
  defp release(nil), do: :ok
  defp release(repo), do: App.Lock.release(repo)

  @spec run_git(String.t(), App.Lock.repo()) :: port()
  defp run_git(service, repo) do
    :ok = ensure_bare(repo)

    Port.open(
      {:spawn_executable, System.find_executable("git")},
      [:binary, :exit_status, args: [service, repo]]
    )
  end

  @spec ensure_bare(App.Lock.repo()) :: :ok
  defp ensure_bare(repo), do: if(File.dir?(repo), do: :ok, else: init_bare(repo))

  @spec init_bare(App.Lock.repo()) :: :ok
  defp init_bare(repo) do
    {_output, 0} = System.cmd("git", ["init", "--bare", "-b", "main", repo])
    :ok
  end

  @spec deny(:ssh.connection_ref(), :ssh.channel_id(), GitCommand.reason(), state()) ::
          {:stop, :ssh.channel_id(), state()}
  defp deny(connection, channel, reason, state) do
    _ = :ssh_connection.send(connection, channel, 1, "githerb: #{reason}\n")
    _ = :ssh_connection.exit_status(connection, channel, 128)
    {:stop, channel, state}
  end
end
