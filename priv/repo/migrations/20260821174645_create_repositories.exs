defmodule Githerb.Repo.Migrations.CreateRepositories do
  use Ecto.Migration

  def change do
    create table(:repositories) do
      add :user_id, references(:users, on_delete: :delete_all), null: false
      add :name, :citext, null: false
      add :description, :string
      add :visibility, :string, null: false, default: "private"

      timestamps(type: :utc_datetime)
    end

    # One name per owner. Two people may both have a repository called site.
    create unique_index(:repositories, [:user_id, :name])
  end
end
