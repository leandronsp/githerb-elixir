defmodule Githerb.SSH.KeyStore do
  @moduledoc """
  Answers "may this key in?" from the database instead of an authorized_keys
  file.

  The account is found by fingerprint, not by the SSH username, which is why
  every remote is `git@host` the way GitHub's is: the key is the identity, and
  the username carries nothing.
  """

  @behaviour :ssh_server_key_api

  alias Githerb.Accounts
  alias Githerb.SSH.Identity

  @impl true
  def host_key(algorithm, options), do: :ssh_file.host_key(algorithm, options)

  @impl true
  def is_auth_key(key, _user, _options) do
    key
    |> fingerprint()
    |> Accounts.get_user_by_ssh_fingerprint()
    |> accept()
  end

  @spec fingerprint(:public_key.public_key()) :: String.t()
  defp fingerprint(key), do: to_string(:ssh.hostkey_fingerprint(:sha256, key))

  @spec accept(Accounts.User.t() | nil) :: boolean()
  defp accept(nil), do: false

  defp accept(user) do
    :ok = Identity.offer(user)
    true
  end
end
