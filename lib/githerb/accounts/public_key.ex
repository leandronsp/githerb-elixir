defmodule Githerb.Accounts.PublicKey do
  @moduledoc """
  A public key as the user pastes it, in OpenSSH `authorized_keys` format.

  A value object: parsing proves the key is real and yields the fingerprint that
  identifies it. The fingerprint is the one `ssh-keygen -lf` prints, so a user
  can compare what we show against what their machine says.

  The body drops the comment, because the comment is a label the user's machine
  chose and the same key pasted from two machines is still one key.
  """

  @enforce_keys [:algorithm, :fingerprint, :body]
  defstruct [:algorithm, :fingerprint, :body, :comment]

  @algorithms ~w(ssh-ed25519 ssh-rsa ecdsa-sha2-nistp256 ecdsa-sha2-nistp384 ecdsa-sha2-nistp521)

  @type t :: %__MODULE__{
          algorithm: String.t(),
          fingerprint: String.t(),
          body: String.t(),
          comment: String.t() | nil
        }

  @type reason :: :blank | :invalid | :private_key | :unsupported_algorithm | :multiple_keys

  @spec parse(String.t()) :: {:ok, t()} | {:error, reason()}
  def parse(text) do
    with :ok <- refuse_private_key(text),
         {:ok, line} <- single_line(text),
         {:ok, algorithm, blob, comment} <- split(line),
         :ok <- supported(algorithm),
         {:ok, key} <- decode(algorithm, blob) do
      {:ok,
       %__MODULE__{
         algorithm: algorithm,
         fingerprint: to_string(:ssh.hostkey_fingerprint(:sha256, key)),
         body: algorithm <> " " <> blob,
         comment: comment
       }}
    end
  end

  # A pasted private key is several lines, so without this it would surface as
  # "more than one key", which sends the user looking in the wrong place.
  @spec refuse_private_key(String.t()) :: :ok | {:error, :private_key}
  defp refuse_private_key(text) do
    if String.contains?(text, "-----BEGIN"), do: {:error, :private_key}, else: :ok
  end

  @spec single_line(String.t()) :: {:ok, String.t()} | {:error, :blank | :multiple_keys}
  defp single_line(text) do
    case text
         |> String.split("\n", trim: true)
         |> Enum.map(&String.trim/1)
         |> Enum.reject(&(&1 == "")) do
      [] -> {:error, :blank}
      [line] -> {:ok, line}
      _many -> {:error, :multiple_keys}
    end
  end

  @spec split(String.t()) :: {:ok, String.t(), String.t(), String.t() | nil} | {:error, :invalid}
  defp split(line) do
    case String.split(line, " ", parts: 3) do
      [algorithm, blob] -> {:ok, algorithm, blob, nil}
      [algorithm, blob, ""] -> {:ok, algorithm, blob, nil}
      [algorithm, blob, comment] -> {:ok, algorithm, blob, String.trim(comment)}
      _ -> {:error, :invalid}
    end
  end

  # Only something shaped like an ssh key type earns "unsupported". Anything else
  # is not a key at all, and saying so is the more useful answer.
  @spec supported(String.t()) :: :ok | {:error, :invalid | :unsupported_algorithm}
  defp supported(algorithm) when algorithm in @algorithms, do: :ok

  defp supported(algorithm) do
    if String.match?(algorithm, ~r/^(ssh-|ecdsa-sha2-|sk-)/),
      do: {:error, :unsupported_algorithm},
      else: {:error, :invalid}
  end

  @spec decode(String.t(), String.t()) :: {:ok, :public_key.public_key()} | {:error, :invalid}
  defp decode(algorithm, blob) do
    case :ssh_file.decode(algorithm <> " " <> blob <> "\n", :auth_keys) do
      [{key, _attributes}] -> {:ok, key}
      _ -> {:error, :invalid}
    end
  rescue
    _ -> {:error, :invalid}
  end
end
