defmodule App.SSHChannel do
  @behaviour :ssh_server_channel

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

    case App.GitCommand.parse(to_string(command)) do
      {:ok, %{service: service, repo: repo}} ->
        {:ok, %{state | port: run_git(service, repo)}}

      {:error, reason} ->
        deny(connection, channel, reason, state)
    end
  end

  def handle_ssh_msg({:ssh_cm, _connection, {:data, _channel, 0, data}}, state) do
    Port.command(state.port, data)
    {:ok, state}
  end

  def handle_ssh_msg({:ssh_cm, _connection, _message}, state), do: {:ok, state}

  @impl true
  def terminate(_reason, _state), do: :ok

  defp run_git(service, repo) do
    File.dir?(repo) || System.cmd("git", ["init", "--bare", "-b", "main", repo])

    Port.open(
      {:spawn_executable, System.find_executable("git")},
      [:binary, :exit_status, args: [service, repo]]
    )
  end

  defp deny(connection, channel, reason, state) do
    :ssh_connection.send(connection, channel, 1, "githerb: #{reason}\n")
    :ssh_connection.exit_status(connection, channel, 128)
    {:stop, channel, state}
  end
end
