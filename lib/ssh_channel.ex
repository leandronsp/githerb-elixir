defmodule App.SSHChannel do
  @behaviour :ssh_server_channel 
  @root "priv/repos"

  @impl true
  def init(_opts), do: {:ok, %{channel: nil, connection: nil, port: nil}}

  @impl true
  def handle_msg({:ssh_channel_up, channel, connection}, state) do
    {:ok, %{state | channel: channel, connection: connection}}
  end

  def handle_msg({port, {:data, data}}, %{port: port} = state) do
    :ssh_connection.send(state.connection, state.channel, data)
    {:ok, state}
  end

  def handle_msg({port, {:exit_status, code}}, %{port: port} = state) do
    :ssh_connection.send_eof(state.connection, state.channel)
    :ssh_connection.exit_status(state.connection, state.channel, code)
    {:stop, state.channel, state}
  end

  def handle_msg(_message, state), do: {:ok, state}

  @impl true
  def handle_ssh_msg({:ssh_cm, connection, {:exec, channel, want_reply, command}}, state) do
    :ssh_connection.reply_request(connection, want_reply, :success, channel)
    {:ok, %{state | port: run_git(to_string(command))}}
  end

  def handle_ssh_msg({:ssh_cm, _connection, {:data, _channel, 0, data}}, state) do
    Port.command(state.port, data)
    {:ok, state}
  end

  def handle_ssh_msg({:ssh_cm, _connection, _message}, state), do: {:ok, state}

  defp run_git(command) do
    [service, path] = String.split(command, " ", parts: 2)
    repo = Path.join(@root, path |> String.trim("'") |> Path.basename())
    File.dir?(repo) || System.cmd("git", ["init", "--bare", "-b", "main", repo])
    args = [String.replace_prefix(service, "git-", ""), repo]
    Port.open({:spawn_executable, System.find_executable("git")}, [:binary, :exit_status, args: args])
  end

  @impl true
  def terminate(_reason, _state), do: :ok
end
