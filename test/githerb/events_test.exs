defmodule Githerb.EventsTest do
  use ExUnit.Case, async: true

  alias Githerb.Events

  # A topic per test, because the suite is async and :repos is a global firehose
  # that Githerb.RepoTest also publishes to.
  setup do
    {:ok, topic: :"topic-#{System.unique_integer([:positive])}"}
  end

  test "a subscriber receives what is broadcast", %{topic: topic} do
    :ok = Events.subscribe(topic)
    :ok = Events.broadcast(topic, {:granted, "priv/repos/x.git"})

    assert_receive {Events, {:granted, "priv/repos/x.git"}}
  end

  test "broadcasting with nobody listening is not an error", %{topic: topic} do
    assert :ok = Events.broadcast(topic, {:released, "priv/repos/nobody.git"})
  end

  test "a process only receives the topic it subscribed to", %{topic: topic} do
    :ok = Events.subscribe(topic)
    :ok = Events.broadcast(:another_topic, {:granted, "priv/repos/x.git"})

    refute_receive {Events, _event}, 100
  end

  test "every subscriber of a topic receives the event", %{topic: topic} do
    parent = self()

    task =
      Task.async(fn ->
        :ok = Events.subscribe(topic)
        send(parent, :ready)
        assert_receive {Events, {:queued, "priv/repos/x.git", 1}}
      end)

    assert_receive :ready, 1_000
    :ok = Events.subscribe(topic)
    :ok = Events.broadcast(topic, {:queued, "priv/repos/x.git", 1})

    assert_receive {Events, {:queued, "priv/repos/x.git", 1}}
    Task.await(task)
  end
end
