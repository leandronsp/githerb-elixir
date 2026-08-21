defmodule Githerb.SSH.Channel do
  @moduledoc """
  One process per SSH channel. Transport only.

  It parses nothing and decides nothing: `Githerb.Git.Command` says what the
  client asked for, `Githerb.SSH.Identity` says who is asking,
  `Githerb.Repositories` says whether that is allowed, and this process owns the
  `Port` and moves bytes.

  The catch-all `handle_msg/2` clause is load bearing. The channel runs with
  `trap_exit` on, so every `Port` it opens delivers an `{:EXIT, port, :normal}`
  to the mailbox, and OTP answers an uncaught `function_clause` there by closing
  the connection with no log at all.
  """

  @behaviour :ssh_server_channel

  alias Githerb.Events
  alias Githerb.Git.Command
  alias Githerb.Git.Lock
  alias Githerb.Repositories
  alias Githerb.SSH.Identity

  @refusals %{
    malformed: "that is not a git command",
    unknown_service: "only git fetch and push are served here",
    invalid_path: "a repository is owner/name, as in git@host:you/site.git",
    unauthenticated: "this key is not registered with any githerb account",
    not_found: "no such repository",
    forbidden: "you do not have access to that repository"
  }

  @typep state :: %{
           channel: :ssh.channel_id() | nil,
           connection: :ssh.connection_ref() | nil,
           port: port() | nil,
           guard: Path.t() | nil,
           repo: Path.t() | nil,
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

    case resolve(connection, to_string(command)) do
      {:ok, service, mode, repo} ->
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

  @spec resolve(:ssh.connection_ref(), String.t()) ::
          {:ok, String.t(), Command.mode(), Path.t()}
          | {:error, Command.reason() | :unauthenticated | Repositories.reason()}
  defp resolve(connection, line) do
    with {:ok, command} <- Command.parse(line),
         {:ok, user} <- Identity.fetch(connection),
         {:ok, path} <- Repositories.authorize(user, command.owner, command.name, command.mode) do
      {:ok, command.service, command.mode, path}
    end
  end

  @spec guard(Command.mode(), Path.t()) :: Path.t() | nil
  defp guard(:write, repo) do
    :ok = Lock.acquire(repo)
    repo
  end

  defp guard(:read, _repo), do: nil

  @spec release(Path.t() | nil) :: :ok
  defp release(nil), do: :ok
  defp release(repo), do: Lock.release(repo)

  @spec run_git(String.t(), Path.t()) :: port()
  defp run_git(service, repo) do
    Port.open(
      {:spawn_executable, System.find_executable("git")},
      [:binary, :exit_status, args: [service, repo]]
    )
  end

  @spec deny(:ssh.connection_ref(), :ssh.channel_id(), atom(), state()) ::
          {:stop, :ssh.channel_id(), state()}
  defp deny(connection, channel, reason, state) do
    message = Map.get(@refusals, reason, to_string(reason))
    _ = :ssh_connection.send(connection, channel, 1, "githerb: #{message}\n")
    _ = :ssh_connection.exit_status(connection, channel, 128)
    {:stop, channel, state}
  end
end
