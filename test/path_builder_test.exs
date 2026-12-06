defmodule Voodoo.PathBuilderTest do
  use ExUnit.Case, async: true

  defmodule FakeRouter do
    # one LiveView mounted at two paths with the same number of params, another at a single path, and one at a path with one param and one with two (its one-param-plus-query-string head has the same pattern as its two-param head)
    # plus one named with `as:`, mounted first without an action and then with one (its no-action query-string head would otherwise take the action as a query string)
    def __routes__ do
      [
        live_route("/feed", Voodoo.PathBuilderTest.FeedLive),
        live_route("/feed/local", Voodoo.PathBuilderTest.FeedLive),
        live_route("/other", Voodoo.PathBuilderTest.OtherLive),
        live_route("/param/:tab", Voodoo.PathBuilderTest.ParamLive),
        live_route("/param/:tab/:id", Voodoo.PathBuilderTest.ParamLive),
        live_route("/events", Voodoo.PathBuilderTest.EventsLive, nil, "events"),
        live_route("/events/past", Voodoo.PathBuilderTest.EventsLive, :past, "events"),
        # a no-action route with a path param, declared before an action route of the same arity (its param would otherwise take the action)
        live_route(
          "/events/category/:category_ref",
          Voodoo.PathBuilderTest.EventsLive,
          nil,
          "events"
        ),
        live_route("/events/map", Voodoo.PathBuilderTest.EventsLive, :map, "events")
      ]
    end

    defp live_route(path, plug, action \\ nil, helper \\ "live") do
      %{
        path: path,
        helper: helper,
        plug: Phoenix.LiveView.Plug,
        plug_opts: action,
        metadata: %{phoenix_live_view: {plug, action}}
      }
    end
  end

  defp clauses, do: Voodoo.PathBuilder.handle_clauses(:path, FakeRouter, nil)

  defp head_args({:def, _, [{:path, _, args}, _body]}),
    do: Macro.prewalk(args, &Macro.update_meta(&1, fn _ -> [] end))

  test "identical heads are generated only once" do
    heads = Enum.map(clauses(), &head_args/1)

    assert heads == Enum.uniq(heads)
  end

  test "compiling the generated clauses emits no warnings, and the first route wins" do
    quoted =
      quote do
        defmodule Voodoo.PathBuilderTest.Generated do
          (unquote_splicing(clauses()))
        end
      end

    warnings =
      ExUnit.CaptureIO.capture_io(:stderr, fn ->
        Code.compile_quoted(quoted)
      end)

    refute warnings =~ "cannot match"
    assert warnings == ""

    generated = Voodoo.PathBuilderTest.Generated
    assert apply(generated, :path, [:conn, Voodoo.PathBuilderTest.FeedLive]) == "/feed"
    assert apply(generated, :path, [:conn, Voodoo.PathBuilderTest.OtherLive]) == "/other"
    assert apply(generated, :path, [:conn, Voodoo.PathBuilderTest.ParamLive, "x"]) == "/param/x"

    assert apply(generated, :path, [:conn, :events]) == "/events"
    assert apply(generated, :path, [:conn, :events, :past]) == "/events/past"
    assert apply(generated, :path, [:conn, Voodoo.PathBuilderTest.EventsLive]) == "/events"

    assert apply(generated, :path, [:conn, Voodoo.PathBuilderTest.EventsLive, :past]) ==
             "/events/past"

    assert apply(generated, :path, [:conn, :events, :map]) == "/events/map"

    assert apply(generated, :path, [:conn, Voodoo.PathBuilderTest.EventsLive, :map]) ==
             "/events/map"
  end
end
