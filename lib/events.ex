defmodule App.Events do
  @moduledoc """
  Publish/subscribe over a `Registry` with duplicate keys.

  No dependency: for a single node this is all pub/sub is. `phoenix_pubsub`
  earns its place when there is a second node, which is a different
  conversation.

  Subscribers receive `{App.Events, event}`, so a `handle_info/2` can tell our
  messages from everything else in its mailbox.
  """

  @typedoc "The queue lifecycle of a repository, plus what the channel finished."
  @type event ::
          {:queued, App.Lock.repo(), non_neg_integer()}
          | {:granted, App.Lock.repo()}
          | {:released, App.Lock.repo()}
          | {:finished, App.Lock.repo(), String.t(), non_neg_integer()}

  @type topic :: atom()

  @spec subscribe(topic()) :: :ok
  def subscribe(topic) do
    {:ok, _pid} = Registry.register(App.EventRegistry, topic, [])
    :ok
  end

  @spec broadcast(topic(), event()) :: :ok
  def broadcast(topic, event) do
    Registry.dispatch(App.EventRegistry, topic, fn subscribers ->
      for {pid, _value} <- subscribers, do: send(pid, {__MODULE__, event})
    end)
  end
end
