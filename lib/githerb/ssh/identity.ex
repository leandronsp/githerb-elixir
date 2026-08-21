defmodule Githerb.SSH.Identity do
  @moduledoc """
  Who authenticated on a given SSH connection.

  OTP hands a channel a `connection_ref`, which is the pid of the connection
  handler. That same process runs the key callbacks, so `self()` inside
  `is_auth_key/3` is the pid the channel later receives. This module is the
  bridge between those two moments, and the registry key is that pid, which
  means `Registry` monitors it for us and the entry disappears with the
  connection.

  An offered key is only a candidate. A client with several keys in its agent
  offers each one until the server accepts, and only then signs. `connectfun`
  fires once, in the same process, after a signature verified, and that is what
  promotes the last candidate. A channel that finds no authenticated identity
  refuses the command.
  """

  alias Githerb.Accounts.User

  @registry Githerb.SSH.IdentityRegistry

  @doc "Records the account a key the client offered belongs to."
  @spec offer(User.t()) :: :ok
  def offer(%User{} = user) do
    case Registry.register(@registry, self(), {:offered, user}) do
      {:ok, _pid} -> :ok
      {:error, {:already_registered, _pid}} -> update({:offered, user})
    end
  end

  @doc "Promotes the last offer once the signature has verified."
  @spec authenticated(charlist(), term(), charlist()) :: :ok
  def authenticated(_user, _peer, _method) do
    case Registry.lookup(@registry, self()) do
      [{_pid, {_state, user}}] -> update({:authenticated, user})
      [] -> :ok
    end
  end

  @doc "The account on a connection, once it has really authenticated."
  @spec fetch(pid()) :: {:ok, User.t()} | {:error, :unauthenticated}
  def fetch(connection) do
    case Registry.lookup(@registry, connection) do
      [{_pid, {:authenticated, user}}] -> {:ok, user}
      _ -> {:error, :unauthenticated}
    end
  end

  @spec update({:offered | :authenticated, User.t()}) :: :ok
  defp update(value) do
    {_new, _old} = Registry.update_value(@registry, self(), fn _ -> value end)
    :ok
  end
end
