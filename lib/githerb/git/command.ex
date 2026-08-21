defmodule Githerb.Git.Command do
  @moduledoc """
  Translates the `exec` line the git client sends over the SSH session.

  There are three services and nothing else, which makes this table an
  allowlist: any other token would be forwarded as a git subcommand. The
  command name may arrive dashed or spaced, because the protocol docs let the
  client override the "command name". The path arrives sq-quoted, with embedded
  quotes escaped as `'\\''`.

  Parsing yields an owner and a name and nothing more. It never touches the
  filesystem and never decides who may do what: resolving that pair to a
  directory belongs to `Githerb.Repositories`, which is also where the answer
  depends on who is asking.
  """

  @enforce_keys [:service, :mode, :owner, :name]
  defstruct [:service, :mode, :owner, :name]

  @services %{
    "git-receive-pack" => {"receive-pack", :write},
    "git-upload-pack" => {"upload-pack", :read},
    "git-upload-archive" => {"upload-archive", :read}
  }

  @segment ~r/\A[a-z0-9][a-z0-9._-]*\z/

  @typedoc "Whether the service reads the repository or writes to it."
  @type mode :: :read | :write

  @typedoc "Why a line was refused."
  @type reason :: :malformed | :unknown_service | :invalid_path

  @type t :: %__MODULE__{
          service: String.t(),
          mode: mode(),
          owner: String.t(),
          name: String.t()
        }

  @spec parse(String.t()) :: {:ok, t()} | {:error, reason()}
  def parse(command) do
    with {:ok, token, path} <- split(dashed(command)),
         {:ok, service, mode} <- service(token),
         {:ok, owner, name} <- repository(path) do
      {:ok, %__MODULE__{service: service, mode: mode, owner: owner, name: name}}
    end
  end

  @spec dashed(String.t()) :: String.t()
  defp dashed("git " <> rest), do: "git-" <> rest
  defp dashed(command), do: command

  @spec split(String.t()) :: {:ok, String.t(), String.t()} | {:error, :malformed}
  defp split(command) do
    case String.split(command, " ", parts: 2) do
      [token, path] -> {:ok, token, path}
      _ -> {:error, :malformed}
    end
  end

  @spec service(String.t()) :: {:ok, String.t(), mode()} | {:error, :unknown_service}
  defp service(token) do
    case Map.fetch(@services, token) do
      {:ok, {service, mode}} -> {:ok, service, mode}
      :error -> {:error, :unknown_service}
    end
  end

  @spec repository(String.t()) ::
          {:ok, String.t(), String.t()} | {:error, :malformed | :invalid_path}
  defp repository(path) do
    with {:ok, unquoted} <- dequote(String.trim(path)) do
      unquoted |> String.downcase() |> segments() |> validate()
    end
  end

  # ssh://host/alice/site.git and ~alice/site.git both name the same pair.
  @spec segments(String.t()) :: [String.t()]
  defp segments("/" <> rest), do: segments(rest)
  defp segments("~" <> rest), do: segments(rest)
  defp segments(path), do: path |> String.trim_trailing("/") |> String.split("/")

  @spec validate([String.t()]) :: {:ok, String.t(), String.t()} | {:error, :invalid_path}
  defp validate([owner, name]) do
    name = String.replace_suffix(name, ".git", "")

    if String.match?(owner, @segment) and String.match?(name, @segment),
      do: {:ok, owner, name},
      else: {:error, :invalid_path}
  end

  defp validate(_segments), do: {:error, :invalid_path}

  # Git escapes a single quote by closing, escaping and reopening: 'it'\''s.git'.
  @spec dequote(String.t()) :: {:ok, String.t()} | {:error, :malformed}
  defp dequote("'" <> rest), do: dequote(rest, "")
  defp dequote(path), do: {:ok, path}

  @spec dequote(String.t(), String.t()) :: {:ok, String.t()} | {:error, :malformed}
  defp dequote("", _acc), do: {:error, :malformed}
  defp dequote("'\\''" <> rest, acc), do: dequote(rest, acc <> "'")
  defp dequote("'", acc), do: {:ok, acc}
  defp dequote("'" <> _rest, _acc), do: {:error, :malformed}
  defp dequote(<<char::8, rest::binary>>, acc), do: dequote(rest, acc <> <<char>>)
end
