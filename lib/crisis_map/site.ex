defmodule CrisisMap.Site do
  @moduledoc """
  The published site, generated from the registry.

  What GitHub Pages serves is not a hand-written description of the project:
  it is this renderer over `CrisisMap.Capabilities`, `CrisisMap.Catalog` and
  `CrisisMap.OpenAPI`, so the published pages and the running system are the
  same declaration twice. The API explorer on the site reads the same OpenAPI
  document the application serves at `/openapi.json`.

  `pages/0` is the route layer: one page per path and one page per entity (every
  capability, event type, geocoding status and reference point), each with its
  title, description and breadcrumb trail. The layout is the Flowbite 4
  marketing shell adapted from the site-kit partials: a fixed navbar that
  collapses under `md`, a breadcrumb, a sitemap footer and an Alpine theme
  toggle, all on Flowbite's semantic tokens. `pages/build.sh` then compiles the
  stylesheet, adds the self-hosted Flowbite, Alpine and Swagger UI, and derives
  canonical URLs, OpenGraph cards, JSON-LD, `sitemap.xml`, `robots.txt` and
  `llms.txt` from these pages (`pages/site-kit.json` names the same site).
  """

  alias CrisisMap.Capabilities
  alias CrisisMap.Capability
  alias CrisisMap.Catalog
  alias CrisisMap.OpenAPI

  @name "Crisis Map"
  @url "https://korczis.github.io/crisis-map/"
  @source_url "https://github.com/korczis/crisis-map"
  @description "Incident reports normalised, geocoded and stored as PostGIS points, " <>
                 "with one capability registry projected onto the CLI, JSON API, OpenAPI and MCP."

  @sections [
    {:overview, "Overview", ""},
    {:capabilities, "Capabilities", "capabilities.html"},
    {:catalog, "Catalog", "catalog.html"},
    {:api, "API explorer", "swagger.html"}
  ]

  @path_steps [
    {"Source record", "A raw incident report, as the source wrote it.",
     "CrisisMap.Ingest.Source"},
    {"Normalise", "Types, times and text cleaned against the catalog.",
     "CrisisMap.Ingest.Normalizer"},
    {"Persist", "Stored idempotently on the source's external_id.", "CrisisMap.Events"},
    {"Geocode", "The location text resolved by a local Nominatim.", "CrisisMap.Geocoding"},
    {"Store the position", "geography(Point,4326), or NULL with the reason.",
     "CrisisMap.Events.Event"},
    {"Query", "PostGIS ST_DWithin and ST_Distance.", "CrisisMap.Events"},
    {"LiveView", "The map, the list, the detail panel and the filters.", "CrisisMapWeb.MapLive"}
  ]

  # Flowbite 4 classes used in more than one place.
  @link "font-medium text-fg-brand underline underline-offset-2 hover:no-underline"
  @block_link "inline-flex min-h-11 min-w-11 items-center font-medium text-fg-brand " <>
                "underline-offset-2 hover:underline"
  @button "inline-flex min-h-12 items-center justify-center gap-2 rounded-base bg-brand px-6 " <>
            "py-3 text-base font-medium text-white shadow-xs hover:bg-brand-strong " <>
            "focus:outline-none focus:ring-4 focus:ring-brand-medium"
  @button_alt "inline-flex min-h-12 items-center justify-center rounded-base border " <>
                "border-default-medium bg-neutral-secondary-medium px-6 py-3 text-base " <>
                "font-medium text-heading shadow-xs hover:bg-neutral-tertiary-medium " <>
                "focus:outline-none focus:ring-4 focus:ring-neutral-tertiary"
  @card "min-w-0 rounded-base border border-default bg-neutral-primary-soft p-6 shadow-xs"
  @code "rounded-sm bg-neutral-secondary-medium px-1.5 py-0.5 font-mono text-heading"
  @h2 "mb-4 text-2xl font-bold tracking-tight text-heading"

  @doc "The site's name."
  @spec name() :: String.t()
  def name, do: @name

  @doc "The production URL of the site, where every canonical URL starts."
  @spec url() :: String.t()
  def url, do: @url

  @doc "The site's description: the landing's, and the default of every card."
  @spec description() :: String.t()
  def description, do: @description

  @doc "Every file of the site, as a map of relative path to content."
  @spec files() :: %{String.t() => iodata()}
  def files do
    pages()
    |> Map.new(&{&1.path, render(&1)})
    |> Map.merge(%{
      "404.html" => render(not_found()),
      "favicon.svg" => favicon(),
      "openapi.json" => Jason.encode_to_iodata!(OpenAPI.spec(), pretty: true)
    })
  end

  @doc """
  Every page of the site: the landing, the indexes, the API explorer and one
  page per entity. Each is a map of `path`, `section`, `title`, `heading`
  (HTML), `crumb`, `lead` (HTML), `description`, `trail` (the ancestors as
  `{label, path}`), `body` (HTML), `styles` and `scripts`.
  """
  @spec pages() :: [map()]
  def pages do
    [landing(), capabilities_page()] ++
      Enum.map(Capabilities.all(), &capability_page/1) ++
      [catalog_page()] ++
      Enum.map(Catalog.event_types(), &event_type_page/1) ++
      Enum.map(Catalog.geocoding_statuses(), &status_page/1) ++
      Enum.map(Catalog.reference_points(), &place_page/1) ++
      [api_page()]
  end

  @doc "The path of a capability's page."
  @spec entity_path(Capability.t()) :: String.t()
  def entity_path(%Capability{name: name}), do: "capabilities/#{name}.html"

  @doc "The path of the page of a catalog entry of `kind`."
  @spec entity_path(:event_type | :status | :place, String.t()) :: String.t()
  def entity_path(:event_type, id), do: "catalog/event-types/#{id}.html"
  def entity_path(:status, id), do: "catalog/geocoding-statuses/#{id}.html"
  def entity_path(:place, id), do: "catalog/reference-points/#{id}.html"

  @doc """
  Text cut at a word to at most `max` characters, ending in an ellipsis when
  cut: a description stays within the 170 characters a search result shows.
  """
  @spec clip(String.t(), pos_integer()) :: String.t()
  def clip(text, max) do
    if String.length(text) <= max do
      text
    else
      String.replace(String.slice(text, 0, max - 1), ~r/\s+\S*$/, "") <> "…"
    end
  end

  # -- pages ------------------------------------------------------------------

  defp page(fields) do
    Map.merge(
      %{section: nil, trail: [], styles: [], scripts: [], lead: "", heading: nil, crumb: nil},
      Map.new(fields)
    )
  end

  defp landing do
    page(
      path: "index.html",
      section: :overview,
      title: @name,
      description: @description,
      trail: nil,
      body: landing_body(Capabilities.all())
    )
  end

  defp landing_body(capabilities) do
    """
    <section class="border-b border-default bg-neutral-primary" aria-labelledby="hero-title">
      <div class="mx-auto grid max-w-screen-xl grid-cols-1 gap-12 px-4 py-12 sm:py-16 lg:grid-cols-12 lg:px-6 lg:py-24">
        <div class="min-w-0 lg:col-span-7">
          <p class="mb-6 inline-flex items-center gap-2 rounded-base border border-default bg-neutral-primary-soft px-3 py-1.5 text-sm font-medium text-heading shadow-xs">
            <span class="h-2 w-2 rounded-full bg-brand" aria-hidden="true"></span>
            Generated from the capability registry
          </p>
          <h1 id="hero-title" class="mb-6 text-4xl font-extrabold tracking-tight text-balance text-heading md:text-5xl lg:text-6xl">#{@name}</h1>
          <p class="mb-8 max-w-2xl text-lg leading-8 text-pretty text-body sm:text-xl">
            Incident reports, normalised, geocoded against a local Nominatim and stored
            as PostGIS geography. One vertical path from a raw record to a point on a
            map, and one registry from which every surface is generated.
          </p>
          <div class="flex flex-col gap-3 sm:flex-row">
            <a href="capabilities.html" class="#{@button}">Browse the capabilities
              <svg class="h-5 w-5 rtl:rotate-180" aria-hidden="true" fill="none" viewBox="0 0 24 24"><path stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M19 12H5m14 0-4 4m4-4-4-4"/></svg>
            </a>
            <a href="swagger.html" class="#{@button_alt}">Open the API explorer</a>
          </div>
        </div>
        <dl class="grid min-w-0 grid-cols-2 gap-4 self-center lg:col-span-5" aria-label="#{@name} at a glance">
          #{stat(length(capabilities), "capabilities", "capabilities.html")}
          #{stat(length(Catalog.event_types()), "event types", "catalog.html#event-types")}
          #{stat(length(Catalog.geocoding_statuses()), "geocoding statuses", "catalog.html#geocoding-statuses")}
          #{stat(length(Catalog.reference_points()), "reference points", "catalog.html#reference-points")}
        </dl>
      </div>
    </section>

    <section class="border-b border-default bg-neutral-secondary-soft" aria-labelledby="path-title">
      <div class="mx-auto max-w-screen-xl px-4 py-12 sm:py-16 lg:px-6">
        <h2 id="path-title" class="#{@h2}">The path</h2>
        <p class="mb-8 max-w-3xl text-lg text-body">From a raw record to a point on the operator's map, through one module per step.</p>
        <ol class="grid grid-cols-1 gap-4 sm:grid-cols-2 lg:grid-cols-4">
          #{@path_steps |> Enum.with_index(1) |> Enum.map_join("\n", &path_step/1)}
        </ol>
      </div>
    </section>

    <section class="bg-neutral-primary" aria-labelledby="surfaces-title">
      <div class="mx-auto max-w-screen-xl px-4 py-12 sm:py-16 lg:px-6">
        <h2 id="surfaces-title" class="#{@h2}">Surfaces</h2>
        <p class="mb-8 max-w-3xl text-lg text-body">
          #{length(capabilities)} capabilities are declared once and projected onto
          each of these. None of them can offer an operation the others do not.
        </p>
        <dl class="divide-y divide-default overflow-hidden rounded-base border border-default bg-neutral-primary-soft shadow-xs">
          #{Enum.map_join(surfaces(), "\n", &surface_row/1)}
        </dl>
      </div>
    </section>

    <section class="border-t border-default bg-neutral-secondary-soft" aria-labelledby="provenance-title">
      <div class="mx-auto max-w-screen-xl px-4 py-12 sm:py-16 lg:px-6">
        <h2 id="provenance-title" class="#{@h2}">Provenance</h2>
        <p class="max-w-3xl text-lg leading-8 text-body">
          Every stored event separates what the source said from what this system
          worked out. The source fields are normalised, never invented; the derived
          fields always carry the evidence that produced them, and an unknown
          position is #{code("NULL")} with a status that says why, never a
          guessed coordinate.
        </p>
      </div>
    </section>
    """
  end

  defp surfaces do
    [
      ["Command line", code("mix crisis_map.run <capability>")],
      ["JSON API", code("/api/v1/…")],
      [
        "OpenAPI",
        ~s(<a href="openapi.json" class="#{@block_link}">openapi.json</a> and the ) <>
          ~s(<a href="swagger.html" class="#{@block_link}">API explorer</a>)
      ],
      ["MCP", code("POST /mcp") <> " (JSON-RPC: initialize, tools/list, tools/call)"],
      ["Cockpit", code("/cockpit")],
      [
        "Documentation",
        ~s(<a href="capabilities.html" class="#{@block_link}">capabilities</a> and the ) <>
          ~s(<a href="catalog.html" class="#{@block_link}">catalog</a>)
      ]
    ]
  end

  defp surface_row([surface, where]) do
    ~s(<div class="grid gap-1 px-4 py-3 md:grid-cols-[12rem_1fr] md:items-center md:gap-4"><dt class="font-medium text-heading">#{surface}</dt><dd class="text-body">#{where}</dd></div>)
  end

  defp stat(count, label, href) do
    """
    <div class="flex flex-col rounded-base border border-default bg-neutral-primary-soft p-4 shadow-xs">
      <dt class="order-2"><a href="#{href}" class="#{@block_link}">#{label}</a></dt>
      <dd class="text-3xl font-extrabold tracking-tight text-heading">#{count}</dd>
    </div>
    """
  end

  defp path_step({{name, detail, module}, index}) do
    """
    <li class="min-w-0 rounded-base border border-default bg-neutral-primary-soft p-4 shadow-xs sm:p-6">
      <p class="mb-1 text-sm font-semibold uppercase tracking-wide text-fg-brand sm:mb-2">Step #{index}</p>
      <h3 class="mb-2 text-lg font-bold text-heading">#{name}</h3>
      <p class="mb-3 text-base text-body">#{esc(detail)}</p>
      <p><code class="#{@code}">#{module |> esc() |> String.replace(".", ".<wbr>")}</code></p>
    </li>
    """
  end

  defp capabilities_page do
    capabilities = Capabilities.all()
    count = length(capabilities)

    page(
      path: "capabilities.html",
      section: :capabilities,
      title: "Capabilities",
      lead: "#{count} operations, each declared once and projected onto every surface.",
      description:
        "Every operation of Crisis Map, declared once in the capability registry: " <>
          "its HTTP route, command line, MCP tool, parameters and return value.",
      body: """
      <div x-data="filter">
        <div class="mb-6 max-w-xl">
          <label for="capability-filter" class="mb-2 block text-base font-medium text-heading">Filter by name, summary or tag</label>
          <input id="capability-filter" type="search" x-model="q" autocomplete="off" placeholder="for example events" class="block min-h-12 w-full rounded-base border border-default-medium bg-neutral-secondary-medium px-4 py-3 text-base text-heading shadow-xs placeholder:text-body focus:border-brand focus:ring-brand">
          <p class="mt-2 text-base text-body" aria-live="polite"><span x-text="count">#{count}</span> of #{count} shown</p>
        </div>
        <ul class="grid grid-cols-1 gap-4 md:grid-cols-2">
          #{Enum.map_join(capabilities, "\n", &capability_card/1)}
        </ul>
      </div>
      """
    )
  end

  defp capability_card(%Capability{} = capability) do
    search = Enum.join([capability.name, capability.summary | capability.tags], " ")

    """
    <li id="#{capability.name}" data-search="#{esc(String.downcase(search))}" x-show="shows($el.dataset.search)" class="#{@card} scroll-mt-20">
      <h2 class="mb-2 text-xl font-bold text-heading"><a href="#{entity_path(capability)}" class="#{@block_link} font-mono wrap-anywhere">#{capability.name}</a></h2>
      <p class="mb-4 text-base text-body">#{esc(capability.summary)}</p>
      <p class="flex flex-wrap gap-2">#{badge(Capability.http(capability))}#{Enum.map_join(capability.tags, "", &badge/1)}</p>
    </li>
    """
  end

  defp capability_page(%Capability{} = capability) do
    description =
      clip(
        "#{capability.summary}: the #{capability.name} capability of Crisis Map, served as " <>
          "#{Capability.http(capability)}, on the command line and as the MCP tool " <>
          "#{Capability.tool_name(capability)}.",
        170
      )

    page(
      path: entity_path(capability),
      section: :capabilities,
      title: capability.name,
      heading: ~s(<span class="font-mono">#{capability.name}</span>),
      lead: esc(capability.summary),
      description: description,
      trail: [{"Capabilities", "capabilities.html"}],
      body: capability_body(capability)
    )
  end

  defp capability_body(capability) do
    tag = List.first(capability.tags, "default")

    """
    <div class="grid gap-8 lg:grid-cols-3">
      <div class="min-w-0 space-y-8 lg:col-span-2">
        <section aria-labelledby="what">
          <h2 id="what" class="#{@h2}">What it does</h2>
          #{paragraphs(capability.description)}
          <p class="mt-4 text-base text-body"><span class="font-medium text-heading">Returns:</span> #{inline(capability.returns)}</p>
        </section>
        <section aria-labelledby="parameters">
          <h2 id="parameters" class="#{@h2}">Parameters</h2>
          #{params_table(capability)}
        </section>
        #{examples_section(capability)}
      </div>
      <aside class="min-w-0" aria-labelledby="surfaces">
        <div class="#{@card}">
          <h2 id="surfaces" class="mb-4 text-xl font-bold text-heading">Surfaces</h2>
          <dl class="space-y-4 text-base">
            <div><dt class="font-medium text-heading">HTTP</dt><dd class="mt-1 break-words">#{code(Capability.http(capability))}</dd></div>
            <div><dt class="font-medium text-heading">Command line</dt><dd class="mt-1">#{pre(Capability.cli(capability), "Command line")}</dd></div>
            <div><dt class="font-medium text-heading">MCP tool</dt><dd class="mt-1">#{code(Capability.tool_name(capability))}</dd></div>
            <div><dt class="font-medium text-heading">Changes data</dt><dd class="mt-1 text-body">#{yes_no(capability.mutating)}</dd></div>
          </dl>
          <a href="../swagger.html#/#{tag}/#{capability.name}" class="#{@button_alt} mt-6 w-full">Open in the API explorer</a>
        </div>
      </aside>
    </div>
    """
  end

  defp params_table(%Capability{params: []}),
    do: ~s(<p class="text-base text-body">No parameters.</p>)

  defp params_table(%Capability{params: params}) do
    table(
      "Parameters",
      ["Parameter", "Type", "Required", "Description"],
      Enum.map(params, fn param ->
        [
          code(to_string(param.name)),
          code(to_string(param.type)),
          yes_no(Map.get(param, :required, false)),
          inline(param.description)
        ]
      end)
    )
  end

  defp examples_section(%Capability{examples: []}), do: ""

  defp examples_section(%Capability{} = capability) do
    """
    <section aria-labelledby="examples">
      <h2 id="examples" class="#{@h2}">Examples</h2>
      <ul class="space-y-4">
        #{Enum.map_join(capability.examples, "\n", &example(capability, &1))}
      </ul>
    </section>
    """
  end

  defp example(capability, example) do
    args =
      Enum.map_join(example.params, "", fn {key, value} ->
        " --#{Capability.dashed(key)} #{inspect(value)}"
      end)

    """
    <li>
      <p class="mb-2 text-base text-heading">#{esc(example.description)}</p>
      #{pre("mix crisis_map.run #{capability.name}#{args}", example.description)}
    </li>
    """
  end

  defp catalog_page do
    page(
      path: "catalog.html",
      section: :catalog,
      title: "Catalog",
      lead:
        "The vocabulary every surface shares: event types, geocoding statuses and reference points.",
      description:
        "The Crisis Map vocabulary every surface shares: the event types with their colours, " <>
          "the geocoding statuses and the reference points.",
      body: """
      <div class="space-y-12">
        <section id="event-types" class="scroll-mt-20" aria-labelledby="event-types-title">
          <h2 id="event-types-title" class="#{@h2}">Event types</h2>
          #{table("Event types", ["Id", "Label", "Colour", "Meaning"], Enum.map(Catalog.event_types(), &event_type_row/1))}
        </section>
        <section id="geocoding-statuses" class="scroll-mt-20" aria-labelledby="geocoding-statuses-title">
          <h2 id="geocoding-statuses-title" class="#{@h2}">Geocoding statuses</h2>
          #{table("Geocoding statuses", ["Id", "Coordinates known", "Meaning"], Enum.map(Catalog.geocoding_statuses(), &status_row/1))}
        </section>
        <section id="reference-points" class="scroll-mt-20" aria-labelledby="reference-points-title">
          <h2 id="reference-points-title" class="#{@h2}">Reference points</h2>
          #{table("Reference points", ["Id", "Label", "Latitude", "Longitude"], Enum.map(Catalog.reference_points(), &place_row/1))}
        </section>
      </div>
      """
    )
  end

  defp event_type_row(type) do
    [
      entity_link(entity_path(:event_type, type.id), type.id),
      ~s(<span lang="cs">#{esc(type.label)}</span>),
      swatch(type.color),
      esc(type.description)
    ]
  end

  defp status_row(status) do
    [
      entity_link(entity_path(:status, status.id), status.id),
      yes_no(status.coordinates_known),
      esc(status.description)
    ]
  end

  defp place_row(point) do
    [
      entity_link(entity_path(:place, point.id), point.id),
      ~s(<span lang="cs">#{esc(point.label)}</span>),
      to_string(point.lat),
      to_string(point.lon)
    ]
  end

  defp entity_link(path, id),
    do: ~s(<a href="#{path}" class="#{@block_link} font-mono">#{esc(id)}</a>)

  defp event_type_page(type) do
    filters = Enum.filter(Capabilities.all(), &has_param?(&1, :type))

    page(
      path: entity_path(:event_type, type.id),
      section: :catalog,
      title: "#{type.label} (#{type.id})",
      heading: ~s(<span lang="cs">#{esc(type.label)}</span>),
      crumb: type.label,
      lead: esc(type.description),
      description:
        clip(
          "The #{type.id} event type of the Crisis Map catalog: #{type.description} " <>
            "Its id, label and map colour.",
          170
        ),
      trail: [{"Catalog", "catalog.html"}, {"Event types", "catalog.html#event-types"}],
      body: """
      <div class="grid gap-8 lg:grid-cols-3">
        #{facts([{"Id", code(type.id)}, {"Label", ~s(<span lang="cs">#{esc(type.label)}</span>)}, {"Map colour", swatch(type.color)}])}
        <section class="min-w-0 lg:col-span-2" aria-labelledby="filter">
          <h2 id="filter" class="#{@h2}">Filter by it</h2>
          <p class="mb-4 text-base text-body">Every capability that takes a #{code("type")} parameter accepts #{code(type.id)}:</p>
          <ul class="space-y-4">
            #{Enum.map_join(filters, "\n", &filter_example(&1, type.id))}
          </ul>
        </section>
      </div>
      """
    )
  end

  defp filter_example(capability, id) do
    """
    <li>
      <a href="../../#{entity_path(capability)}" class="#{@block_link} font-mono">#{capability.name}</a>
      #{pre("mix crisis_map.run #{capability.name} --type #{inspect(id)}", capability.name)}
    </li>
    """
  end

  defp status_page(status) do
    page(
      path: entity_path(:status, status.id),
      section: :catalog,
      title: "Geocoding status #{status.id}",
      heading: ~s(<span class="font-mono">#{status.id}</span>),
      crumb: status.id,
      lead: esc(status.description),
      description:
        clip(
          "The #{status.id} geocoding status of Crisis Map: #{status.description} " <>
            "Whether an event in it has coordinates.",
          170
        ),
      trail: [
        {"Catalog", "catalog.html"},
        {"Geocoding statuses", "catalog.html#geocoding-statuses"}
      ],
      body: """
      <div class="grid gap-8 lg:grid-cols-3">
        #{facts([{"Id", code(status.id)}, {"Coordinates known", yes_no(status.coordinates_known)}])}
        <section class="min-w-0 lg:col-span-2" aria-labelledby="meaning">
          <h2 id="meaning" class="#{@h2}">What it means</h2>
          <p class="text-base text-body">#{esc(status.description)} #{coordinates_note(status.coordinates_known)}</p>
        </section>
      </div>
      """
    )
  end

  defp coordinates_note(true),
    do: "An event in this status carries a position and is drawn on the map."

  defp coordinates_note(false),
    do:
      "An event in this status has no position: its coordinates are NULL, never guessed, " <>
        "and the status says why."

  defp place_page(point) do
    near = Enum.filter(Capabilities.all(), &(has_param?(&1, :lat) and has_param?(&1, :lon)))
    osm = "https://www.openstreetmap.org/?mlat=#{point.lat}&mlon=#{point.lon}"

    page(
      path: entity_path(:place, point.id),
      section: :catalog,
      title: "#{point.label}, a reference point",
      heading: ~s(<span lang="cs">#{esc(point.label)}</span>),
      crumb: point.label,
      lead: "A reference point of the catalog at #{point.lat}, #{point.lon}.",
      description:
        "#{point.label} (#{point.id}), a reference point of the Crisis Map catalog at " <>
          "latitude #{point.lat} and longitude #{point.lon}, for proximity queries.",
      trail: [{"Catalog", "catalog.html"}, {"Reference points", "catalog.html#reference-points"}],
      body: """
      <div class="grid gap-8 lg:grid-cols-3">
        #{facts([{"Id", code(point.id)}, {"Latitude", to_string(point.lat)}, {"Longitude", to_string(point.lon)}, {"Map", ~s(<a href="#{esc(osm)}" class="#{@block_link}" rel="noopener">OpenStreetMap</a>)}])}
        <section class="min-w-0 lg:col-span-2" aria-labelledby="near">
          <h2 id="near" class="#{@h2}">Events near it</h2>
          <p class="mb-4 text-base text-body">Every capability that takes a position answers for this point:</p>
          <ul class="space-y-4">
            #{Enum.map_join(near, "\n", &near_example(&1, point))}
          </ul>
        </section>
      </div>
      """
    )
  end

  defp near_example(capability, point) do
    """
    <li>
      <a href="../../#{entity_path(capability)}" class="#{@block_link} font-mono">#{capability.name}</a>
      #{pre("mix crisis_map.run #{capability.name} --lat #{point.lat} --lon #{point.lon}", capability.name)}
    </li>
    """
  end

  defp has_param?(%Capability{params: params}, name), do: Enum.any?(params, &(&1.name == name))

  defp api_page do
    spec = OpenAPI.spec()

    page(
      path: "swagger.html",
      section: :api,
      title: "API explorer",
      lead:
        ~s(Swagger UI over <a href="openapi.json" class="#{@link}">openapi.json</a>, ) <>
          "the OpenAPI #{spec["openapi"]} document (version #{spec["info"]["version"]}) " <>
          "the application serves at #{code("/openapi.json")}, inferred from the same " <>
          "registry. This static copy describes the API; run the application to call it.",
      description:
        "The Crisis Map HTTP API in Swagger UI: every operation of the capability registry " <>
          "with its parameters, inferred into one OpenAPI document.",
      styles: ["assets/swagger-ui/swagger-ui.css"],
      scripts: ["assets/swagger-ui/swagger-ui-bundle.js", "assets/swagger.js"],
      body: """
      <div class="swagger-host overflow-hidden rounded-base border border-default shadow-xs">
        <div id="swagger"></div>
      </div>
      <noscript><p class="mt-4 text-base text-body">The explorer needs JavaScript; the document itself is <a href="openapi.json" class="#{@link}">openapi.json</a>.</p></noscript>
      """
    )
  end

  defp not_found do
    page(
      path: "404.html",
      title: "Page not found",
      lead: "There is no page at this address. It may have moved when the site was regenerated.",
      description:
        "There is no page at this address of Crisis Map. Start again from the overview, " <>
          "the capabilities or the catalog.",
      trail: nil,
      absolute: true,
      body: """
      <div class="flex flex-col gap-3 sm:flex-row">
        <a href="#{base_path()}" class="#{@button}">Back to the overview</a>
        <a href="#{base_path()}capabilities.html" class="#{@button_alt}">Browse the capabilities</a>
      </div>
      """
    )
  end

  # -- layout -------------------------------------------------------------------

  defp render(page) do
    root = root(page)

    styles =
      Enum.map_join(page.styles, "", &~s(    <link rel="stylesheet" href="#{root}#{&1}">\n))

    scripts =
      Enum.map_join(page.scripts, "", &~s(    <script defer src="#{root}#{&1}"></script>\n))

    """
    <!doctype html>
    <html lang="en">
      <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta name="theme-color" content="#1d4ed8">
        <title>#{esc(page_title(page.title))}</title>
        <meta name="description" content="#{esc(page.description)}">
        <script>
          // Flowbite's dark-mode rule, before the first paint: the remembered choice, else the system's.
          if (localStorage.getItem('color-theme') === 'dark' || (!('color-theme' in localStorage) &&
            window.matchMedia('(prefers-color-scheme: dark)').matches)) {
            document.documentElement.classList.add('dark');
          } else {
            document.documentElement.classList.remove('dark');
          }
        </script>
        <link rel="icon" href="#{root}favicon.svg" type="image/svg+xml">
        <link rel="stylesheet" href="#{root}assets/site.css">
    #{styles}#{breadcrumb_ld(page)}  </head>
      <body class="bg-neutral-primary text-body antialiased">
        <a href="#main" class="sr-only z-50 rounded-base bg-brand font-medium text-white focus:not-sr-only focus:fixed focus:start-4 focus:top-4 focus:px-4 focus:py-3">Skip to the content</a>
    #{navbar(page, root)}
        <main id="main" class="pt-16">
    #{content(page, root)}
        </main>
    #{footer(root)}
        <script defer src="#{root}assets/flowbite.min.js"></script>
    #{scripts}    <script type="module" src="#{root}assets/app.js"></script>
      </body>
    </html>
    """
  end

  # The prefix that turns a site path into a link from this page: relative, so the
  # site works under any base path, but absolute for the 404 page, which GitHub
  # Pages serves at every missing address.
  defp root(%{absolute: true}), do: base_path()
  defp root(%{path: path}), do: String.duplicate("../", length(Path.split(path)) - 1)

  defp href("", ""), do: "./"
  defp href(root, path), do: root <> path

  defp base_path, do: URI.parse(@url).path

  # "Crisis Map · Crisis Map" helps nobody.
  defp page_title(@name), do: @name
  defp page_title(title), do: "#{title} · #{@name}"

  defp content(%{path: "index.html", body: body}, _root), do: body

  defp content(page, root) do
    """
    <div class="mx-auto max-w-screen-xl px-4 py-8 lg:px-6 lg:py-12">
      #{breadcrumb(page, root)}
      <header class="mb-8 max-w-3xl">
        <h1 class="mb-4 text-3xl font-extrabold tracking-tight text-heading md:text-4xl">#{page.heading || esc(page.title)}</h1>
        <p class="text-lg leading-8 text-body">#{page.lead}</p>
      </header>
      #{page.body}
    </div>
    """
  end

  defp navbar(page, root) do
    items =
      Enum.map_join(@sections, "\n", fn {section, label, path} ->
        current = if section == page.section, do: ~s( aria-current="page"), else: ""

        ~s(<li><a href="#{href(root, path)}"#{current} class="flex min-h-11 items-center rounded-base px-3 py-2 text-base font-medium text-heading hover:bg-neutral-tertiary aria-[current=page]:text-fg-brand md:px-0 md:hover:bg-transparent md:hover:text-fg-brand">#{label}</a></li>)
      end)

    """
    <header>
      <nav class="fixed start-0 top-0 z-40 w-full border-b border-default bg-neutral-primary/90 backdrop-blur-md" aria-label="Main">
        <div class="mx-auto flex max-w-screen-xl flex-wrap items-center justify-between gap-x-6 px-4 py-2 lg:px-6">
          <a href="#{href(root, "")}" class="flex min-h-11 items-center gap-2.5 rounded-base focus:outline-none focus-visible:ring-4 focus-visible:ring-brand-medium">
            #{mark()}
            <span class="text-xl font-bold tracking-tight text-heading">#{@name}</span>
          </a>
          <div class="flex items-center gap-1 md:order-2">
            <button id="theme-toggle" type="button" x-data aria-pressed="false" :aria-pressed="String($store.theme.dark)" @click="$store.theme.toggle()" class="inline-flex h-11 w-11 items-center justify-center rounded-base text-body hover:bg-neutral-tertiary hover:text-heading focus:outline-none focus:ring-4 focus:ring-neutral-tertiary">
              <span class="sr-only">Dark mode</span>
              <svg class="h-5 w-5 dark:hidden" fill="currentColor" viewBox="0 0 20 20" aria-hidden="true"><path d="M17.293 13.293A8 8 0 016.707 2.707a8.001 8.001 0 1010.586 10.586z"/></svg>
              <svg class="hidden h-5 w-5 dark:block" fill="none" viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="4" stroke="currentColor" stroke-width="2"/><path stroke="currentColor" stroke-linecap="round" stroke-width="2" d="M12 2v2m0 16v2M4.93 4.93l1.41 1.41m11.32 11.32 1.41 1.41M2 12h2m16 0h2M4.93 19.07l1.41-1.41M17.66 6.34l1.41-1.41"/></svg>
            </button>
            <a href="#{@source_url}" class="hidden min-h-11 items-center gap-2 rounded-base bg-brand px-4 text-base font-medium text-white shadow-xs hover:bg-brand-strong focus:outline-none focus:ring-4 focus:ring-brand-medium sm:inline-flex">Source</a>
            <button data-collapse-toggle="site-menu" type="button" class="inline-flex h-11 w-11 items-center justify-center rounded-base text-body hover:bg-neutral-tertiary hover:text-heading focus:outline-none focus:ring-4 focus:ring-neutral-tertiary md:hidden" aria-controls="site-menu" aria-expanded="false">
              <span class="sr-only">Open the main menu</span>
              <svg class="h-6 w-6" aria-hidden="true" fill="none" viewBox="0 0 24 24"><path stroke="currentColor" stroke-linecap="round" stroke-width="2" d="M5 7h14M5 12h14M5 17h14"/></svg>
            </button>
          </div>
          <div id="site-menu" class="hidden w-full md:order-1 md:flex md:w-auto md:flex-1 md:items-center">
            <ul class="flex flex-col gap-1 border-t border-default py-3 md:flex-row md:items-center md:gap-6 md:border-0 md:py-0">
              #{items}
            </ul>
          </div>
        </div>
      </nav>
    </header>
    """
  end

  defp mark do
    ~s(<span class="flex h-9 w-9 items-center justify-center rounded-base bg-brand text-white shadow-xs" aria-hidden="true"><svg class="h-5 w-5" fill="none" viewBox="0 0 24 24"><path stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M12 21s-7-6.2-7-11.5a7 7 0 1 1 14 0C19 14.8 12 21 12 21Z"/><circle cx="12" cy="9.5" r="2.5" stroke="currentColor" stroke-width="2"/></svg></span>)
  end

  defp breadcrumb(%{trail: nil}, _root), do: ""

  defp breadcrumb(page, root) do
    chevron =
      ~s(<svg class="h-4 w-4 shrink-0 text-body-subtle rtl:rotate-180" aria-hidden="true" fill="none" viewBox="0 0 24 24"><path stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="m9 5 7 7-7 7"/></svg>)

    ancestors =
      Enum.map_join(page.trail, "\n", fn {label, path} ->
        ~s(<li class="inline-flex items-center gap-1.5">#{chevron}<a href="#{href(root, path)}" class="inline-flex min-h-11 min-w-11 items-center text-base font-medium text-body hover:text-fg-brand">#{esc(label)}</a></li>)
      end)

    """
    <nav class="mb-4 flex" aria-label="Breadcrumb">
      <ol class="inline-flex min-w-0 flex-wrap items-center gap-x-1.5">
        <li class="inline-flex items-center gap-1.5">
          <a href="#{href(root, "")}" class="inline-flex min-h-11 min-w-11 items-center gap-1.5 text-base font-medium text-body hover:text-fg-brand">
            <svg class="h-4 w-4" aria-hidden="true" fill="none" viewBox="0 0 24 24"><path stroke="currentColor" stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="m4 12 8-8 8 8M6 10v10h4v-6h4v6h4V10"/></svg>
            #{@name}
          </a>
        </li>
        #{ancestors}
        <li class="inline-flex min-w-0 items-center gap-1.5" aria-current="page">#{chevron}<span class="truncate text-base font-medium text-body">#{esc(page.crumb || page.title)}</span></li>
      </ol>
    </nav>
    """
  end

  # The BreadcrumbList of the visible trail, so search engines read the same
  # hierarchy the reader sees (site-kit adds the page's own node beside it).
  defp breadcrumb_ld(%{trail: nil}), do: ""

  defp breadcrumb_ld(page) do
    items =
      ([{@name, ""} | page.trail] ++ [{page.crumb || page.title, page.path}])
      |> Enum.with_index(1)
      |> Enum.map(fn {{label, path}, position} ->
        %{"@type" => "ListItem", "position" => position, "name" => label, "item" => @url <> path}
      end)

    json =
      %{
        "@context" => "https://schema.org",
        "@type" => "BreadcrumbList",
        "itemListElement" => items
      }
      |> Jason.encode!()
      |> String.replace("<", "\\u003c")

    ~s(    <script type="application/ld+json">#{json}</script>\n)
  end

  defp footer(root) do
    columns = [
      {"Site", Enum.map(@sections, fn {_section, label, path} -> {label, href(root, path)} end)},
      {"Catalog",
       [
         {"Event types", root <> "catalog.html#event-types"},
         {"Geocoding statuses", root <> "catalog.html#geocoding-statuses"},
         {"Reference points", root <> "catalog.html#reference-points"}
       ]},
      {"Machine-readable",
       [
         {"OpenAPI document", root <> "openapi.json"},
         {"llms.txt", root <> "llms.txt"},
         {"Sitemap", root <> "sitemap.xml"}
       ]}
    ]

    """
    <footer class="border-t border-default bg-neutral-secondary-soft">
      <div class="mx-auto max-w-screen-xl px-4 py-12 lg:px-6 lg:py-16">
        <div class="grid grid-cols-1 gap-10 lg:grid-cols-3">
          <div class="max-w-sm">
            <a href="#{href(root, "")}" class="inline-flex min-h-11 items-center gap-2.5">
              #{mark()}
              <span class="text-xl font-bold tracking-tight text-heading">#{@name}</span>
            </a>
            <p class="mt-4 text-base leading-7 text-body">#{esc(@description)}</p>
          </div>
          <div class="grid grid-cols-2 gap-8 sm:grid-cols-3 lg:col-span-2">
            #{Enum.map_join(columns, "\n", &footer_column/1)}
          </div>
        </div>
        <hr class="my-8 border-default">
        <div class="flex flex-col gap-4 text-base text-body sm:flex-row sm:items-center sm:justify-between">
          <p>Generated by #{code("mix crisis_map.site")} from the capability registry.</p>
          <p><a href="#{@source_url}" class="#{@block_link}">Source on GitHub</a></p>
        </div>
      </div>
    </footer>
    """
  end

  defp footer_column({title, links}) do
    items =
      Enum.map_join(links, "\n", fn {label, href} ->
        ~s(<li><a href="#{href}" class="inline-flex min-h-11 min-w-11 items-center hover:text-fg-brand hover:underline">#{label}</a></li>)
      end)

    """
    <div>
      <h2 class="mb-4 text-sm font-semibold uppercase tracking-wide text-heading">#{title}</h2>
      <ul class="space-y-1 text-body">
        #{items}
      </ul>
    </div>
    """
  end

  defp favicon do
    """
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 32 32"><rect width="32" height="32" rx="7" fill="#1d4ed8"/><path d="M16 27s-8-7-8-13a8 8 0 1 1 16 0c0 6-8 13-8 13Z" fill="none" stroke="#fff" stroke-width="2.5" stroke-linejoin="round"/><circle cx="16" cy="14" r="3" fill="#fff"/></svg>
    """
  end

  # -- components -------------------------------------------------------------

  defp table(caption, headers, rows) do
    head =
      Enum.map_join(headers, "", &~s(<th scope="col" class="px-4 py-3 font-medium">#{&1}</th>))

    body =
      Enum.map_join(rows, "\n", fn [first | rest] ->
        cells = Enum.map_join(rest, "", &~s(<td class="px-4 py-3 align-middle">#{&1}</td>))

        ~s(<tr class="border-b border-default last:border-0"><th scope="row" class="px-4 py-3 align-middle font-medium text-heading">#{first}</th>#{cells}</tr>)
      end)

    """
    <div class="relative overflow-x-auto rounded-base border border-default bg-neutral-primary-soft shadow-xs" role="region" aria-label="#{caption}" tabindex="0">
      <table class="w-full text-left text-base text-body rtl:text-right">
        <thead class="border-b border-default bg-neutral-secondary-soft text-heading"><tr>#{head}</tr></thead>
        <tbody>
          #{body}
        </tbody>
      </table>
    </div>
    """
  end

  defp facts(pairs) do
    rows =
      Enum.map_join(pairs, "\n", fn {term, value} ->
        ~s(<div><dt class="font-medium text-heading">#{term}</dt><dd class="mt-1 text-body">#{value}</dd></div>)
      end)

    """
    <aside class="min-w-0 lg:order-last" aria-label="Facts">
      <dl class="#{@card} space-y-4 text-base">
        #{rows}
      </dl>
    </aside>
    """
  end

  defp pre(text, label) do
    ~s(<pre class="overflow-x-auto rounded-base border border-default bg-neutral-secondary-soft p-4 text-sm text-heading" role="region" aria-label="#{esc(label)}" tabindex="0"><code>#{esc(text)}</code></pre>)
  end

  defp badge(text) do
    ~s(<span class="rounded-base bg-brand-softer px-2.5 py-0.5 font-mono text-sm font-medium text-fg-brand-strong wrap-anywhere">#{esc(text)}</span>)
  end

  defp swatch(color) do
    ~s(<span class="inline-flex items-center gap-2"><span class="inline-block h-4 w-4 rounded-full border border-default" style="background:#{color}" aria-hidden="true"></span>) <>
      code(color) <> "</span>"
  end

  defp code(text), do: ~s(<code class="#{@code}">#{esc(text)}</code>)

  defp yes_no(true), do: "yes"
  defp yes_no(false), do: "no"

  defp paragraphs(text) do
    text
    |> String.split(~r/\n\s*\n/, trim: true)
    |> Enum.map_join("\n", &~s(<p class="mb-4 text-base leading-7 text-body">#{inline(&1)}</p>))
  end

  # Escaped text whose `code spans` become <code>, as the registry writes them.
  defp inline(text) do
    Regex.replace(~r/`([^`]+)`/, esc(String.trim(text)), fn _match, inner ->
      ~s(<code class="#{@code}">#{inner}</code>)
    end)
  end

  defp esc(text) do
    text
    |> to_string()
    |> String.replace("&", "&amp;")
    |> String.replace("<", "&lt;")
    |> String.replace(">", "&gt;")
    |> String.replace("\"", "&quot;")
  end
end
