defmodule Githerb.Repo do
  use Ecto.Repo,
    otp_app: :githerb,
    adapter: Ecto.Adapters.Postgres
end
