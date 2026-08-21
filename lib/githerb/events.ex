defmodule Githerb.Events do
  @moduledoc """
  Publish/subscribe for what happens to a repository.

  Backed by `Phoenix.PubSub`, which the web layer brings into the tree anyway.
  Before Phoenix landed this was a duplicate-key `Registry`, which is all pub/sub
  is on a single node; the interface stayed the same so the swap cost nothing.

  Subscribers receive `{Githerb.Events, event}`, so a `handle_info/2` can tell our
  messages from everything else in its mailbox.
  """

  @typedoc "The queue lifecycle of a repository, plus what the channel finished."
  @type event ::
          {:queued, Githerb.Git.Lock.repo(), non_neg_integer()}
          | {:granted, Githerb.Git.Lock.repo()}
          | {:released, Githerb.Git.Lock.repo()}
          | {:finished, Githerb.Git.Lock.repo(), String.t(), non_neg_integer()}

  @type topic :: atom()

  @spec subscribe(topic()) :: :ok
  def subscribe(topic) do
    :ok = Phoenix.PubSub.subscribe(Githerb.PubSub, to_string(topic))
  end

  @spec broadcast(topic(), event()) :: :ok
  def broadcast(topic, event) do
    :ok = Phoenix.PubSub.broadcast(Githerb.PubSub, to_string(topic), {__MODULE__, event})
  end
end
