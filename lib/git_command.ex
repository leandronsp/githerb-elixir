defmodule App.GitCommand do
  @moduledoc """
  Traduz o `exec` que o cliente git manda pela sessão SSH.

  São três serviços e nada mais, o que faz desta tabela uma allowlist: qualquer
  outro token seria repassado como subcomando do git. O nome do comando pode vir
  com traço ou com espaço, porque a doc do protocolo deixa o cliente sobrescrever
  o "command name". O path vem sq-quoted, com aspas embutidas escapadas como
  `'\\''`.
  """

  @root "priv/repos"

  @services %{
    "git-receive-pack" => {"receive-pack", :write},
    "git-upload-pack" => {"upload-pack", :read},
    "git-upload-archive" => {"upload-archive", :read}
  }

  @type result ::
          {:ok, %{service: String.t(), mode: :read | :write, repo: String.t()}}
          | {:error, :malformed | :unknown_service | :nested_path | :invalid_path}

  @doc """
  Recebe a linha crua do `exec` e devolve o serviço, o modo de acesso e o
  caminho do repositório sob `#{@root}`.
  """
  @spec parse(String.t()) :: result()
  def parse(command) do
    with {:ok, name, path} <- split(dashed(command)),
         {:ok, service, mode} <- service(name),
         {:ok, repo} <- repo(path) do
      {:ok, %{service: service, mode: mode, repo: Path.join(@root, repo)}}
    end
  end

  defp dashed("git " <> rest), do: "git-" <> rest
  defp dashed(command), do: command

  defp split(command) do
    case String.split(command, " ", parts: 2) do
      [name, path] -> {:ok, name, path}
      _ -> {:error, :malformed}
    end
  end

  defp service(name) do
    case Map.fetch(@services, name) do
      {:ok, {service, mode}} -> {:ok, service, mode}
      :error -> {:error, :unknown_service}
    end
  end

  defp repo(path) do
    with {:ok, unquoted} <- dequote(String.trim(path)) do
      unquoted |> strip_home() |> validate()
    end
  end

  # O git escapa aspa simples fechando, escapando e reabrindo: 'it'\''s.git'.
  defp dequote("'" <> rest), do: dequote(rest, "")
  defp dequote(path), do: {:ok, path}

  defp dequote("", _acc), do: {:error, :malformed}
  defp dequote("'\\''" <> rest, acc), do: dequote(rest, acc <> "'")
  defp dequote("'", acc), do: {:ok, acc}
  defp dequote("'" <> _rest, _acc), do: {:error, :malformed}
  defp dequote(<<char::8, rest::binary>>, acc), do: dequote(rest, acc <> <<char>>)

  defp strip_home("/" <> rest), do: rest
  defp strip_home("~" <> rest), do: rest |> String.split("/", parts: 2) |> List.last()
  defp strip_home(path), do: path

  defp validate(name) when name in ["", ".", ".."], do: {:error, :invalid_path}

  defp validate(name) do
    if String.contains?(name, "/"), do: {:error, :nested_path}, else: {:ok, name}
  end
end
