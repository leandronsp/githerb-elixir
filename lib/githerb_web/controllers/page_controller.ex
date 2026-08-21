defmodule GitherbWeb.PageController do
  use GitherbWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
