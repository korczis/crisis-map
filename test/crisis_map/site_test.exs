defmodule CrisisMap.SiteTest do
  @moduledoc """
  The published site as `CrisisMap.Site` renders it, before the build in
  `pages/` adds the stylesheet, scripts and SEO files: one page per route and
  per entity, each with one heading, a title and a description a search result
  can show, links that resolve, a breadcrumb that search engines read the same
  way the reader does, and the same site name, URL and description as the
  site-kit configuration of the build.

  Some tests swap the capability providers, which is global configuration, so
  the module is synchronous.
  """
  use ExUnit.Case, async: false

  alias CrisisMap.Capabilities
  alias CrisisMap.Capability
  alias CrisisMap.Catalog
  alias CrisisMap.Site

  defmodule Bare do
    @moduledoc "A provider whose capability has no tags, parameters or examples."
    @behaviour CrisisMap.Capabilities.Provider

    @impl true
    def capabilities do
      [
        %Capability{
          name: "bare.thing",
          summary: String.duplicate("A summary long enough to be clipped ", 6),
          description: "First paragraph with `code`.\n\nSecond paragraph.",
          http: %{method: :post, path: "/api/v1/bare"},
          returns: "Nothing.",
          mutating: true,
          handler: fn _ -> {:ok, nil} end
        }
      ]
    end
  end

  # Files the build in pages/ adds after this renderer: links to them are not broken.
  @built ~w(assets/site.css assets/flowbite.min.js assets/app.js assets/swagger.js
            assets/swagger-ui/swagger-ui.css assets/swagger-ui/swagger-ui-bundle.js
            llms.txt sitemap.xml)

  defp html_pages, do: Enum.filter(Site.files(), fn {path, _} -> path =~ ~r/\.html$/ end)

  defp text(content), do: IO.iodata_to_binary(content)

  describe "the route layer" do
    test "has the indexes, the API explorer, the 404 page and one page per entity" do
      paths = Map.keys(Site.files())

      for path <- ~w(index.html capabilities.html catalog.html swagger.html 404.html
                     openapi.json favicon.svg) do
        assert path in paths
      end

      for capability <- Capabilities.all(), do: assert(Site.entity_path(capability) in paths)
      for t <- Catalog.event_types(), do: assert(Site.entity_path(:event_type, t.id) in paths)
      for s <- Catalog.geocoding_statuses(), do: assert(Site.entity_path(:status, s.id) in paths)
      for p <- Catalog.reference_points(), do: assert(Site.entity_path(:place, p.id) in paths)

      assert length(Site.pages()) + 1 == length(html_pages())
    end

    test "every page has one h1, a title of 10-65 and a description of 50-170 characters" do
      for {path, content} <- html_pages() do
        html = text(content)
        assert length(Regex.scan(~r/<h1\b/, html)) == 1, path
        [_, title] = Regex.run(~r/<title>([^<]*)<\/title>/, html)
        assert String.length(title) in 10..65, "#{path}: #{title}"
        [_, description] = Regex.run(~r/<meta name="description" content="([^"]*)">/, html)
        assert String.length(description) in 50..170, "#{path}: #{description}"
        assert html =~ ~s(<html lang="en">)
      end
    end

    test "every relative link names a page of the site or a file the build adds" do
      files = Map.keys(Site.files()) ++ @built

      for {path, content} <- html_pages(), path != "404.html" do
        for [_, ref] <- Regex.scan(~r/(?:href|src)="([^"#]+)[^"]*"/, text(content)),
            not String.starts_with?(ref, ["http", "/"]) do
          target =
            path
            |> Path.dirname()
            |> Path.join(ref)
            |> Path.expand("/")
            |> String.trim_leading("/")

          target = if target == "", do: "index.html", else: target
          assert target in files, "#{path} links #{ref}"
        end
      end
    end

    test "the 404 page links by absolute paths under the base, as Pages serves it anywhere" do
      html = text(Site.files()["404.html"])
      base = URI.parse(Site.url()).path

      assert html =~ ~s(href="#{base}assets/site.css")
      assert html =~ ~s(href="#{base}" class=)
      refute html =~ ~s(href="../)
      refute html =~ "application/ld+json"
    end

    test "the breadcrumb's JSON-LD names the trail the reader sees" do
      html = text(Site.files()[Site.entity_path(:event_type, "fire")])
      [_, json] = Regex.run(~r/<script type="application\/ld\+json">(.*?)<\/script>/, html)
      items = Jason.decode!(json)["itemListElement"]

      assert Enum.map(items, & &1["name"]) == ["Crisis Map", "Catalog", "Event types", "Požár"]

      assert List.last(items)["item"] ==
               Site.url() <> Site.entity_path(:event_type, "fire")

      assert html =~ ~s(aria-label="Breadcrumb")
      refute text(Site.files()["index.html"]) =~ "BreadcrumbList"
    end

    test "the landing counts what the registry and the catalog hold" do
      html = text(Site.files()["index.html"])

      assert html =~ ~s(>#{length(Capabilities.all())}</dd>)
      assert html =~ ~s(>#{length(Catalog.event_types())}</dd>)
      assert html =~ "CrisisMap.<wbr>Ingest.<wbr>Normalizer"
    end

    test "entity pages link back to the capabilities that use them" do
      fire = text(Site.files()[Site.entity_path(:event_type, "fire")])
      assert fire =~ ~s(href="../../capabilities/events.list.html")
      assert fire =~ ~s(mix crisis_map.run events.list --type &quot;fire&quot;)

      praha = text(Site.files()[Site.entity_path(:place, "praha")])
      assert praha =~ ~s(href="../../capabilities/events.near.html")
      assert praha =~ "openstreetmap.org/?mlat=50.0755&amp;mlon=14.4378"

      ok = text(Site.files()[Site.entity_path(:status, "ok")])
      assert ok =~ "carries a position"
      assert text(Site.files()[Site.entity_path(:status, "error")]) =~ "never guessed"
    end

    test "the API explorer loads the self-hosted Swagger UI, no CDN" do
      html = text(Site.files()["swagger.html"])

      assert html =~ ~s(<script defer src="assets/swagger-ui/swagger-ui-bundle.js">)
      assert html =~ ~s(<link rel="stylesheet" href="assets/swagger-ui/swagger-ui.css">)
      assert html =~ "OpenAPI 3.1.0 document"

      for {path, content} <- html_pages() do
        refute text(content) =~ ~r/(src|href)="https:\/\/(unpkg|cdn)/, path
      end
    end
  end

  describe "a capability without tags, parameters or examples" do
    setup do
      previous = Application.get_env(:crisis_map, :capability_providers)
      Application.put_env(:crisis_map, :capability_providers, [Bare])
      on_exit(fn -> Application.put_env(:crisis_map, :capability_providers, previous) end)
    end

    test "still gets its page, with a clipped description and the default tag's deep link" do
      html = text(Site.files()["capabilities/bare.thing.html"])

      assert html =~ "No parameters."
      refute html =~ ~s(id="examples")
      assert html =~ ~s(href="../swagger.html#/default/bare.thing")
      assert html =~ ~s(<code class=)
      assert html =~ "Second paragraph."
      assert html =~ ~s(<dd class="mt-1 text-body">yes</dd>)

      [_, description] = Regex.run(~r/<meta name="description" content="([^"]*)">/, html)
      assert String.length(description) <= 170
      assert String.ends_with?(description, "…")
    end
  end

  test "clip/2 keeps short text and cuts long text at a word" do
    assert Site.clip("short", 10) == "short"
    assert Site.clip("one two three four", 12) == "one two…"
  end

  test "the build's site-kit configuration names the same site" do
    config = "pages/site-kit.json" |> File.read!() |> Jason.decode!()

    assert config["site"] == Site.url()
    assert config["name"] == Site.name()
    assert config["description"] == Site.description()
  end

  test "mix crisis_map.site writes every file" do
    out = Path.join(System.tmp_dir!(), "crisis-map-site-#{System.unique_integer([:positive])}")
    on_exit(fn -> File.rm_rf!(out) end)
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)

    Mix.Tasks.CrisisMap.Site.run(["--out", out])

    for path <- Map.keys(Site.files()), do: assert(File.exists?(Path.join(out, path)), path)
    assert_received {:mix_shell, :info, ["wrote " <> _]}
  end
end
