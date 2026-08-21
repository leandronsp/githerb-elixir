defmodule Githerb.SSH.HostKeys do
  @moduledoc """
  The fingerprints of this server's own host keys.

  These are published on the sign-in page on purpose. A first connection asks
  the user to vouch for a key they have never seen, and the only safe way to
  answer is to have obtained the fingerprint over some channel other than the
  connection being vouched for. HTTPS is that channel.
  """

  alias Githerb.Accounts.PublicKey

  @type t :: %{algorithm: String.t(), fingerprint: String.t()}

  @doc "Every host key in the daemon's system directory, ed25519 first."
  @spec all(Path.t()) :: [t()]
  def all(system_dir \\ "priv/ssh") do
    system_dir
    |> Path.join("ssh_host_*_key.pub")
    |> Path.wildcard()
    |> Enum.flat_map(&read/1)
    |> Enum.sort_by(& &1.algorithm)
  end

  @spec read(Path.t()) :: [t()]
  defp read(path) do
    with {:ok, text} <- File.read(path),
         {:ok, key} <- PublicKey.parse(text) do
      [%{algorithm: label(key.algorithm), fingerprint: key.fingerprint}]
    else
      _ -> []
    end
  end

  @spec label(String.t()) :: String.t()
  defp label("ssh-ed25519"), do: "ED25519"
  defp label("ssh-rsa"), do: "RSA"
  defp label("ecdsa-sha2-" <> curve), do: "ECDSA " <> String.upcase(curve)
  defp label(algorithm), do: String.upcase(algorithm)
end
