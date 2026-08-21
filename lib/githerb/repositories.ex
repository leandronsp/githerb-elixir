defmodule Githerb.Repositories do
  @moduledoc """
  Repositories and who may read or write them.

  A repository is a row and a bare directory, in that order. The row is
  inserted first inside a transaction, so a failed `git init` rolls the row
  back and the two never disagree.
  """

  import Ecto.Query

  alias Githerb.Accounts.Scope
  alias Githerb.Accounts.User
  alias Githerb.Repo
  alias Githerb.Repositories.Repository

  @type reason :: :not_found | :forbidden

  @spec list_repositories(Scope.t()) :: [Repository.t()]
  def list_repositories(%Scope{user: user}) do
    Repository
    |> where(user_id: ^user.id)
    |> order_by(asc: :name)
    |> Repo.all()
  end

  @spec get_repository(Scope.t(), String.t()) :: {:ok, Repository.t()} | {:error, :not_found}
  def get_repository(%Scope{user: user}, name) do
    case Repo.get_by(Repository, user_id: user.id, name: name) do
      nil -> {:error, :not_found}
      repository -> {:ok, repository}
    end
  end

  @doc "A blank or filled changeset for the repository form."
  @spec change_repository(Repository.t(), map()) :: Ecto.Changeset.t()
  def change_repository(%Repository{} = repository, attrs \\ %{}),
    do: Repository.changeset(repository, attrs)

  @doc "Creates the row and the bare directory, or neither."
  @spec create_repository(Scope.t(), map()) ::
          {:ok, Repository.t()} | {:error, Ecto.Changeset.t()}
  def create_repository(%Scope{user: user}, attrs) do
    changeset = Repository.changeset(%Repository{user_id: user.id}, attrs)

    Repo.transaction(fn ->
      with {:ok, repository} <- Repo.insert(changeset),
           :ok <- init_bare(path(user.login, repository.name)) do
        repository
      else
        {:error, %Ecto.Changeset{} = invalid} -> Repo.rollback(invalid)
        {:error, :init_failed} -> Repo.rollback(disk_error(changeset))
      end
    end)
  end

  @doc """
  Resolves what an authenticated git connection asked for.

  Reads are allowed on a public repository; everything else needs the owner.
  """
  @spec authorize(User.t(), String.t(), String.t(), :read | :write) ::
          {:ok, Path.t()} | {:error, reason()}
  def authorize(%User{} = user, owner, name, mode) do
    with {:ok, repository, owner_id} <- lookup(owner, name),
         :ok <- permit(mode, repository, owner_id, user.id) do
      {:ok, path(owner, repository.name)}
    end
  end

  @spec lookup(String.t(), String.t()) ::
          {:ok, Repository.t(), integer()} | {:error, :not_found}
  defp lookup(owner, name) do
    query =
      from repository in Repository,
        join: user in User,
        on: user.id == repository.user_id,
        where: user.login == ^owner and repository.name == ^name,
        select: {repository, user.id}

    case Repo.one(query) do
      nil -> {:error, :not_found}
      {repository, owner_id} -> {:ok, repository, owner_id}
    end
  end

  @spec permit(:read | :write, Repository.t(), integer(), integer()) ::
          :ok | {:error, :forbidden}
  defp permit(_mode, _repository, owner_id, owner_id), do: :ok
  defp permit(:read, %Repository{visibility: :public}, _owner_id, _user_id), do: :ok
  defp permit(_mode, _repository, _owner_id, _user_id), do: {:error, :forbidden}

  @doc "Where a repository lives on disk."
  @spec path(String.t(), String.t()) :: Path.t()
  def path(owner, name), do: Path.join([root(), owner, name <> ".git"])

  @spec root() :: Path.t()
  def root, do: Application.get_env(:githerb, :repos_root, "priv/repos")

  @spec init_bare(Path.t()) :: :ok | {:error, :init_failed}
  defp init_bare(path) do
    File.mkdir_p!(Path.dirname(path))

    case System.cmd("git", ["init", "--bare", "-b", "main", path], stderr_to_stdout: true) do
      {_output, 0} -> :ok
      {_output, _status} -> {:error, :init_failed}
    end
  end

  @spec disk_error(Ecto.Changeset.t()) :: Ecto.Changeset.t()
  defp disk_error(changeset),
    do: Ecto.Changeset.add_error(changeset, :name, "could not be created on disk")
end
