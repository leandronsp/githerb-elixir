defmodule Githerb.GitCommand do
  @moduledoc """
  Translates the `exec` line the git client sends over the SSH session.

  There are three services and nothing else, which makes this table an allowlist:
  any other token would be forwarded as a git subcommand. The command name may
  arrive dashed or spaced, because the protocol docs let the client override the
  "command name". The path arrives sq-quoted, with embedded quotes escaped as
  `'\\''`.
  """

  @enforce_keys [:service, :mode, :repo]
  defstruct [:service, :mode, :repo]

  @root "priv/repos"

  @services %{
    "git-receive-pack" => {"receive-pack", :write},
    "git-upload-pack" => {"upload-pack", :read},
    "git-upload-archive" => {"upload-archive", :read}
  }

  @typedoc "Whether the service reads the repository or writes to it."
  @type mode :: :read | :write

  @typedoc "Why a line was refused."
  @type reason :: :malformed | :unknown_service | :nested_path | :invalid_path

  @type t :: %__MODULE__{
          service: String.t(),
          mode: mode(),
          repo: String.t()
        }

  @doc """
  Takes the raw `exec` line and returns the service, the access mode and the
  repository path under `#{@root}`.
  """
  @spec parse(String.t()) :: {:ok, t()} | {:error, reason()}
  def parse(command) do
    with {:ok, name, path} <- split(dashed(command)),
         {:ok, service, mode} <- service(name),
         {:ok, repo} <- repo(path) do
      {:ok, %__MODULE__{service: service, mode: mode, repo: Path.join(@root, repo)}}
    end
  end

  @spec dashed(String.t()) :: String.t()
  defp dashed("git " <> rest), do: "git-" <> rest
  defp dashed(command), do: command

  @spec split(String.t()) :: {:ok, String.t(), String.t()} | {:error, :malformed}
  defp split(command) do
    case String.split(command, " ", parts: 2) do
      [name, path] -> {:ok, name, path}
      _ -> {:error, :malformed}
    end
  end

  @spec service(String.t()) :: {:ok, String.t(), mode()} | {:error, :unknown_service}
  defp service(name) do
    case Map.fetch(@services, name) do
      {:ok, {service, mode}} -> {:ok, service, mode}
      :error -> {:error, :unknown_service}
    end
  end

  @spec repo(String.t()) :: {:ok, String.t()} | {:error, reason()}
  defp repo(path) do
    with {:ok, unquoted} <- dequote(String.trim(path)) do
      unquoted |> strip_home() |> validate()
    end
  end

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

  @spec strip_home(String.t()) :: String.t()
  defp strip_home("/" <> rest), do: rest
  defp strip_home("~" <> rest), do: rest |> String.split("/", parts: 2) |> List.last()
  defp strip_home(path), do: path

  @spec validate(String.t()) :: {:ok, String.t()} | {:error, :nested_path | :invalid_path}
  defp validate(name) when name in ["", ".", ".."], do: {:error, :invalid_path}

  defp validate(name) do
    if String.contains?(name, "/"), do: {:error, :nested_path}, else: {:ok, name}
  end
end
