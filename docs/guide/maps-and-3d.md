# Maps and 3D

[The guide](../controls.md) · Before: [Planning and dashboards](planning-and-dashboards.md) · Next: [HTML, Markdown and rich text](html-markdown-and-rich-text.md)

## mapView

A world map with values by country (colored), markers and routes; it pans, zooms (the wheel, a pinch) and says which country is under the mouse. The map is built in: no tiles, no network.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![mapView, normal](../controls/mapview-normal.png) | ![mapView, touch screen](../controls/mapview-touch-screen.png) | ![mapView, dark scheme](../controls/mapview-dark-scheme.png) |

More states:

| Mouse over |
|---|
| ![mapView, mouse over](../controls/mapview-mouse-over.png) |

```nim
var worldMap = MapState()

mapView(worldMap, height = dp(300), values = [("OM", 120.0), ("AE", 340.0),
    ("SA", 510.0), ("IN", 800.0), ("GB", 380.0), ("US", 950.0)],
        markers = [cityMarker("Muscat", size = 6), cityMarker("London")], routes = [
    MapRoute(fromLat: 23.59, fromLon: 58.41, toLat: 51.51, toLon: -0.13)],
        legendTitle = "Sales")
```

**API**

```nim
proc mapView*(m: var MapState; height = -1;
              values: openArray[(string, float)] = [];
              markers: openArray[MapMarker] = [];
              routes: openArray[MapRoute] = [];
              legend = true; legendTitle = "";
              countryLabels = true; markerLabels = true;
              valueText: proc (v: float): string = nil;
              key = ""; chosen: openArray[string] = []): MapEvent {.discardable.}
```

The world map, `height` pixels high (-1: the room left), as wide as
the space it is in. `values` color the countries (ISO alpha-2 or
alpha-3 codes, or names) from `lowColor` to `highColor`, with a legend;
`markers` and `routes` are drawn over it. Drag to move it, the wheel,
a double click, + / - (with the focus) or its buttons zoom; arrows
move it and Home shows the whole world. The country and marker under
the mouse are named; `clicked` reports a click or a tap.

(0.99.43) A country's regions in place of the world: `MapState.shapes` (`regionShapes`), the
same values (their names or ISO 3166-2 codes: "Dhofar", "OM-ZU"), markers and zoom.
`chosen`: the countries or regions the app has chosen, drawn so -- several at once; a click
gives `clicked` and `code`, and the app chooses (`toggleChosen`). With the focus the arrows
go from country to country -- the nearest that way --, Enter or Space is a click on it, Esc
lets it go; Ctrl and the arrows move the view. A screen reader reads each in view, by name and
value, and can choose it. `MapState.only`: the countries shown (`showPart`), the rest faint.

```nim
proc cityMarker*(name: string; label = "\0"; size = 0.0; color = Color();
                 info = ""): MapMarker
```

A marker at one of the cities the map knows (else at a country of that
name or code), labeled with its name unless `label` is given.

```nim
proc fitTo*(m: var MapState; codes: openArray[string])
```

Zooms the view onto these countries (codes or names). Before the map
was first drawn, it happens when it is.

```nim
proc zoomTo*(m: var MapState; lat, lon: float; zoom: float)
```

Centers the view on a place at a zoom (1: the whole world).

```nim
proc resetView*(m: var MapState)
```

The whole world -- or all of the country whose regions it shows (0.99.43).

```nim
proc countryName*(code: string): string
```

The name of the country with this code (or other name); "" if none.

```nim
proc countryCode*(name: string; alpha3 = true): string
```

The ISO code of the country called `name` (alpha-3, or alpha-2).

```nim
proc latLonOf*(code: string): tuple[lat, lon: float]
```

A point well inside the country (for its label or a marker); (0, 0)
when there is no such country.

## regionShapes: a country's regions

A country's regions in place of the world (0.99.43): `MapState(shapes: regionShapes("OM"))` -- its governorates, states or provinces from Natural Earth (public domain), built in only for the countries the app names, a few KB each. The same values (names or ISO 3166-2 codes), markers and zoom as the world's; `chosen` draws the ones the app has chosen, several at once -- a click gives the region, `toggleChosen` chooses it. With the focus the arrows go from region to region, Enter or Space chooses, Esc lets go; a screen reader reads each by name and value. `showPart(m, wpGcc, alone = true)` shows a part of the world -- the Gulf, the Middle East, Europe (`partCountries`) --, the rest faint; `mapShapes` reads such shapes from bytes of the app's own.

| Normal | Dark scheme |
|---|---|
| ![regionShapes: a country's regions, normal](../controls/regionmap-normal.png) | ![regionShapes: a country's regions, dark scheme](../controls/regionmap-dark-scheme.png) |

```nim
var omanMap = MapState(shapes: regionShapes("OM"))
var omanChosen = @["OM-MA"]

let ev = mapView(omanMap, height = dp(300), chosen = omanChosen, values = [
    ("Muscat", 120.0), ("Dhofar", 40.0), ("Al Batinah North", 80.0)],
                 legendTitle = "Guests")
if ev.clicked and ev.code.len > 0:
  toggleChosen(omanChosen, ev.code)
```

**API**

```nim
template regionShapes*(country: static string): MapShapes
```

(0.99.43) The first-level regions of `country` (ISO alpha-2: "OM", "US", "SA") -- its
governorates, states, provinces -- from Natural Earth's admin-1 (public domain), for a
`mapView` (`MapState.shapes`): coloured by a value, chosen, named, zoomed as the world is.
Built into the app only for the countries it names (a few KB each; the United States' 8).

```nim
var oman = MapState(shapes: regionShapes("OM"))
mapView(oman, values = [("Muscat", 120.0), ("Dhofar", 40.0)])
```

```nim
proc mapShapes*(data: string; country = ""): MapShapes
```

(0.99.43) Shapes of regions from the bytes tools/genregions.py writes -- what `regionShapes`
gives; for a file of the app's own of that form.

```nim
proc toggleChosen*(chosen: var seq[string]; code: string)
```

(0.99.43) `code` chosen if it was not, else not: what a click on a region of a map whose
regions are chosen does (`mapView`'s `chosen`).

```nim
proc showPart*(m: var MapState; p: WorldPart; alone = false)
```

(0.99.43) The view on a part of the world -- the Gulf, the Middle East, Europe --; `alone`:
only its countries shown, the rest faint (`only`). `m.only = @[]` and `resetView` the world
again.

```nim
proc partCountries*(p: WorldPart): seq[string]
```

(0.99.43) The countries of a part of the world (ISO alpha-2) -- Russia left out of Europe and
Asia, which it would stretch to the other side of the world.

```nim
proc shapesRings*(s: MapShapes; i: int): seq[seq[(float, float)]]
```

(0.99.44) Region `i`'s outlines in `s` (`regionShapes`, `mapShapes`): rings of (longitude,
latitude) in degrees, as `countryRings` gives the world's.

## landTiles: a map with no network

Natural Earth's countries (public domain) cut into tiles by the kit (0.99.44): land, sea, coasts, borders and the countries' names, to the street, with no service and no network -- `tileMap`'s zoom, its buttons and scale, markers and shapes over it. `landTiles("OM")` draws the countries it names at 1:10m, their coasts to about a kilometre, built in only for those (a few KB each); the rest of the world at 1:50m. `landStyle(dark = true)` for the night; `landSource` takes outlines of the app's own (`coastFiles`' form). A service's tiles kept for when there is no network: `keepArea` (a dense screen's with `dense = tileDense()`), and `keepProgress` -- the tiles still to come, kept, missing and failed, and why.

| Normal | Dark scheme |
|---|---|
| ![landTiles: a map with no network, normal](../controls/landmap-normal.png) | ![landTiles: a map with no network, dark scheme](../controls/landmap-dark-scheme.png) |

```nim
var gulf = TileMapState(lat: 24.1, lon: 57.3, zoom: 6.6)

tileMap(gulf, landTiles("OM", dark = themeIsDark(ui.theme)), height = 300, markers = [
    MapMarker(lat: 24.3643, lon: 56.7468, label: "Sohar"),
    MapMarker(lat: 23.588, lon: 58.3829, label: "Muscat")])
```

**API**

```nim
template landTiles*(fine: static string = ""; dark = false): TileSource
```

(0.99.44) A map that needs no network, to the street: Natural Earth's countries -- land, sea,
borders and coasts, their names -- drawn into tiles by the kit, with `tileMap`'s zoom, its
buttons and scale, markers and shapes over it. `fine` names countries (ISO alpha-2, "OM" or
"OM,AE") whose 1:10m outline is drawn in place of the world's 1:50m: a coast to about a
kilometre; built into the app only for those (a few KB each; Canada's 160).

```nim
var sohar = TileMapState(lat: 24.36, lon: 56.73, zoom: 12)
tileMap(sohar, landTiles("OM"), markers = hotels)
```

```nim
proc landSource*(fine = ""; outlines: openArray[string] = []; dark = false): TileSource
```

(0.99.44) `landTiles`' source: `outlines` the files `fine`'s countries are read from (as
`coastFiles` gives them; for a file of the app's own of that form). Its first call reads the
world's outlines.

```nim
proc landStyle*(dark = false): VectorStyle
```

(0.99.44) How `landTiles` draws: the sea, the land, the borders and coasts, the countries'
names -- a paper map's colors, or a night's.

```nim
proc coastFiles*(fine: string): seq[string] {.compileTime.}
```

(the 1:10m outline of each country `fine` names, read as the app is built)

```nim
proc keepProgress*(): KeepProgress
```

(0.99.44) How the areas `keepArea` asked for are coming: the tiles still to come, those kept,
missing and failed (and why) since the last `keepArea` that started with none waiting.

```nim
proc tileDense*(): bool
```

(0.99.44) Whether this screen's maps take a service's tiles of twice the pixels (a `hiDpi`
source's "@2x"): what `keepArea(..., dense = tileDense())` keeps for them.

## tileMap

A street map from any map service (OpenStreetMap, Google, Azure Maps, Mapbox, HERE, MapTiler, Esri, TomTom, Stadia, AMap, Tencent, Tianditu) or maps of your own (PMTiles, MBTiles, a folder; vector tiles drawn by the kit): dragged, zoomed with the wheel, fingers, keys and its buttons, with markers, lines, areas, circles and routes over it. Places and routes come from `retroui/geo`. The picture is a vector tile of the guide's own.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![tileMap, normal](../controls/tilemap-normal.png) | ![tileMap, touch screen](../controls/tilemap-touch-screen.png) | ![tileMap, dark scheme](../controls/tilemap-dark-scheme.png) |

```nim
var coast = TileMapState(lat: 23.59341, lon: 58.40332, zoom: 13.25)
let coastTiles = folderSource(sampleRoot / "tiles", "pbf", maxZoom = 12,
                              attribution = "The guide's own map")

tileMap(coast, coastTiles, height = 300,
        markers = [MapMarker(lat: 23.59046, lon: 58.38512, label: "Office")], shapes = [MapShape(
    kind: msLine, points: @[(23.59046, 58.38512), (23.59636, 58.42804)],
    label: "Delivery")])
```

**API**

```nim
proc tileMap*(m: var TileMapState; src: TileSource; height = -1;
              markers: openArray[MapMarker] = []; shapes: openArray[MapShape] = [];
              overlays: openArray[TileSource] = []; showScale = true; showZoom = true;
              key = ""): TileMapEvent {.discardable.}
```

The map of `src`, `height` pixels high (-1: the room left), as wide as
the space it is in; `overlays` drawn over it (labels, sea marks, rain),
`shapes` and `markers` over them. Drag to move it; the wheel, a double
click, two fingers, + / - (with the focus) or its buttons zoom; arrows
move it. `clicked` reports a click or a tap and where.

```nim
proc fitBounds*(m: var TileMapState; south, west, north, east: float)
```

Shows the area from `south`, `west` to `north`, `east` (degrees) as
large as the map shows it (done when it is next drawn).

```nim
proc fitPoints*(m: var TileMapState; points: openArray[LatLon])
```

Shows all of `points` (a route, the markers).

```nim
proc centerOn*(m: var TileMapState; lat, lon: float; zoom = -1.0)
```

Moves the view to `lat`, `lon` (and `zoom` when given).

```nim
proc metersPerPixel*(m: TileMapState): float
```

How many meters a design pixel covers at the middle of the view.

```nim
proc mapPointOf*(m: TileMapState; src: TileSource; p: LatLon): tuple[x, y: int]
```

Where `p` is drawn in the last `tileMap` of `m` (logical pixels).

```nim
proc routeShape*(r: Route; color = Color(); width = 5.0; label = ""): MapShape
```

A route found by `geo.route` as a line on the map.

```nim
proc geoJsonShapes*(text: string; color = Color(); fill = Color()): tuple[shapes: seq[MapShape]; markers: seq[MapMarker]]
```

The lines and areas of a GeoJSON text as shapes, its points as markers.

```nim
proc keepArea*(src: TileSource; south, west, north, east: float; minZoom, maxZoom: int;
               dense = false): string
```

Fetches an area's tiles into the disk cache, for a map that works
without the network (a car, a kiosk); "" when it was asked, else why
not. OpenStreetMap's own servers do not allow it (their rule):
take a service that does, or a .pmtiles file of the area. (0.99.44) A tile is kept as long
as the source's `cacheDays` say (ten years when 0), whatever a map that reads it later says;
`dense` keeps a `hiDpi` source's tiles of twice the pixels, as a dense screen's map reads
them (`tileDense()`; both: call it twice); `keepProgress` tells how they come.

```nim
proc tilesIn*(south, west, north, east: float; minZoom, maxZoom: int): int
```

How many tiles an area has from `minZoom` to `maxZoom`.

```nim
proc loadingTiles*(): int
```

Tiles asked for and not yet come (a map's; `keepProgress` tells `keepArea`'s).

```nim
proc clearTileCache*(disk = false)
```

Forgets the tiles kept in memory (and on the disk with `disk`).

```nim
proc osmTiles*(): TileSource
```

OpenStreetMap's own map (its servers are for light use; your app's
name goes with each request: `tileAgent`).

```nim
proc openTopoMap*(): TileSource
```

OpenTopoMap: heights, contour lines, paths (to zoom 17).

```nim
proc cartoTiles*(style = "light_all"): TileSource
```

CARTO's basemaps: "light_all" (Positron), "dark_all" (Dark Matter),
"rastertiles/voyager" (Voyager); their `_nolabels` and `_only_labels`.

```nim
proc googleTiles*(key: string; mapType = "roadmap"; language = "en-US"; region = "US"): TileSource
```

Google's Map Tiles API (2D tiles): `mapType` "roadmap", "satellite"
or "terrain"; a key with the Map Tiles API enabled.

```nim
proc azureTiles*(key: string; tileset = "microsoft.base.road"; language = ""): TileSource
```

Azure Maps (Render, Get Map Tile): "microsoft.base.road",
"microsoft.base.darkgrey", "microsoft.imagery", "microsoft.base.hybrid.road"...

```nim
proc mapboxTiles*(token: string; style = "mapbox/streets-v12"): TileSource
```

Mapbox's styles as pictures: "mapbox/streets-v12", "mapbox/outdoors-v12",
"mapbox/light-v11", "mapbox/dark-v11", "mapbox/satellite-streets-v12"
or a style of your own ("you/abc123").

```nim
proc mapboxVector*(token: string; style = classicStyle()): TileSource
```

Mapbox Streets v8 as vector tiles, drawn by the kit in `style`.

```nim
proc hereTiles*(key: string; style = "explore.day"): TileSource
```

HERE's Raster Tile API: "explore.day", "explore.night", "lite.day",
"satellite.day", "explore.satellite.day", "logistics.day"...

```nim
proc mapTilerTiles*(key: string; map = "streets-v2"): TileSource
```

MapTiler's maps as pictures: "streets-v2", "outdoor-v2", "basic-v2",
"bright-v2", "satellite", "topo-v2", "dataviz"...

```nim
proc mapTilerVector*(key: string; style = classicStyle()): TileSource
```

MapTiler's vector tiles (OpenMapTiles), drawn by the kit in `style`.

```nim
proc protomapsVector*(key: string; style = classicStyle()): TileSource
```

Protomaps' basemap (its API; or a .pmtiles file of it: `pmtilesSource`).

```nim
proc esriTiles*(service = "World_Street_Map"; token = ""): TileSource
```

Esri's (ArcGIS) basemaps: "World_Street_Map", "World_Imagery",
"World_Topo_Map", "World_Terrain_Base"...; with a token of your
ArcGIS account, through its basemap service.

```nim
proc tomTomTiles*(key: string; layer = "basic"; style = "main"): TileSource
```

TomTom's Map Display API: `layer` "basic", "hybrid" or "labels",
`style` "main" or "night".

```nim
proc stadiaTiles*(key = ""; style = "alidade_smooth"): TileSource
```

Stadia Maps: "alidade_smooth", "alidade_smooth_dark", "outdoors",
"osm_bright", "stamen_toner", "stamen_terrain" (a key, or your app's
web address registered with them).

```nim
proc amapTiles*(satellite = false; language = "zh_cn"): TileSource
```

AMap (Gaode) of China: its streets, or satellite pictures; GCJ-02.

```nim
proc tencentTiles*(): TileSource
```

Tencent's map of China; GCJ-02.

```nim
proc tiandituTiles*(key: string; layer = "vec"): TileSource
```

Tianditu, China's national map (CGCS2000, as GPS): `layer` "vec"
(streets), "img" (satellite), "ter" (terrain); their names over them
are the "cva", "cia", "cta" layers.

```nim
proc pmtilesSource*(path: string; style = classicStyle(); attribution = "© OpenStreetMap contributors"): TileSource
```

A PMTiles archive (a file, or its web address: read in pieces),
raster or vector as it holds.

```nim
proc mbtilesSource*(path: string; style = classicStyle(); attribution = "© OpenStreetMap contributors"): TileSource
```

An MBTiles file, raster or vector as it holds.

```nim
proc folderSource*(dir: string; ext = "png"; maxZoom = 18; attribution = ""): TileSource
```

Tiles in folders of your own: `dir`/z/x/y.`ext` (what a tile tool
writes; "pbf" for vector tiles).

```nim
proc tileJsonSource*(url: string; style = classicStyle()): TileSource
```

A TileJSON's tiles (OpenFreeMap: "https://tiles.openfreemap.org/planet";
a tile server's). Waits for it.

```nim
proc mapKitPage*(token: string; lat, lon: float; zoomMeters = 5000.0): string
```

A page with Apple's map (MapKit JS) for `webView`: `token` a MapKit JS
token of your Apple developer account; the map around `lat`, `lon`,
`zoomMeters` across.

```nim
proc googleMapsPage*(key: string; lat, lon: float; zoom = 12): string
```

A page with Google's own JavaScript map for `webView` (a key with the
Maps JavaScript API enabled).

```nim
proc tileUrl*(s: TileSource; z, x, y: int; dense = false): string
```

The address of tile `z`/`x`/`y` of `s` (`dense`: the one with twice the pixels).

```nim
proc quadkey*(z, x, y: int): string
```

A tile's quadkey (Bing's and Azure's numbering).

## view3d

A 3D view of meshes and models (OBJ, STL): boxes, spheres, cylinders, cones and planes, a grid and axes. Drag to turn it, the wheel to zoom.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![view3d, normal](../controls/view3d-normal.png) | ![view3d, touch screen](../controls/view3d-touch-screen.png) | ![view3d, dark scheme](../controls/view3d-dark-scheme.png) |

More states:

| Keyboard focus |
|---|
| ![view3d, keyboard focus](../controls/view3d-keyboard-focus.png) |

```nim
view3d(modelScene, modelCam, height = 240)
```

**API**

```nim
proc view3d*(scene: var Scene3; cam: var Camera3; height = -1; w = 0; key = "";
             controls = true): View3DEvent {.discardable.}
```

The scene seen by `cam`, `height` pixels high (-1: the room left).
Drag to turn it, Shift or Ctrl + drag (or a finger held a moment,
then moved) to move it, the wheel to zoom; with the focus: arrows turn,
+ / - zoom, Home goes back to the first view. `controls`: zoom and home
buttons in the corner (handy for fingers). A click reports the mesh
under it (`picked`), the mouse resting over one `hovered`.

```nim
proc box*(w, h, d: float; color = color(0, 0, 160); name = "box"): Mesh3
```

A box `w` wide (x), `h` high (y) and `d` deep (z), centered.

```nim
proc sphere*(radius: float; color = color(0, 0, 160); segments = 24; rings = 16;
             name = "sphere"): Mesh3
```

A sphere, shaded smoothly.

```nim
proc cylinder*(radius, height: float; color = color(0, 0, 160); segments = 24;
               name = "cylinder"): Mesh3
```

A cylinder standing on the y axis, centered.

```nim
proc cone*(radius, height: float; color = color(0, 0, 160); segments = 24;
           name = "cone"): Mesh3
```

A cone pointing up the y axis, centered.

```nim
proc plane*(w, d: float; color = color(192, 192, 192); name = "plane"): Mesh3
```

A flat rectangle in the x-z plane (seen from both sides).

```nim
proc loadModel*(path: string): Mesh3
```

An OBJ or STL file (by its extension), centered at the origin and
scaled to 2 units across. Raises `ValueError` or `IOError`.

```nim
proc addGrid*(scene: var Scene3; size = 10.0; divisions = 10; y = 0.0;
              color = color(160, 160, 160))
```

A square grid of lines in the x-z plane, `size` across.

```nim
proc addAxes*(scene: var Scene3; length = 1.0)
```

The x (red), y (green) and z (blue) axes from the origin.

```nim
proc addShadow*(scene: var Scene3; strength = 0.5; softness = 0.06;
                name = "shadow"): int {.discardable.}
```

A soft shadow on the ground under the scene's meshes, as a light high
above casts it: the meshes seen from above, their outline blurred
(`softness`: a share of the scene's size), laid as a see-through
picture on the ground under them. Made from the scene as it is now --
a model's pose, its parts shown or hidden; after they change, call it
again: it puts the new shadow in the old one's place. A flat mesh
lying level (a floor) casts none: the shadow is laid on it. Its mesh's
index; -1 when there is nothing to cast one. (The meshes do not
shadow each other.)

```nim
proc fitView*(scene: Scene3; cam: var Camera3)
```

Aims the camera at the middle of the scene, far enough to see all of
it; Home (and the home button) come back to this view.

```nim
proc camera3*(yaw = 35.0; pitch = 25.0; distance = 6.0; target = vec3(0, 0, 0);
              fov = 40.0): Camera3
```

A camera looking at `target` (see `Camera3`); `resetView` comes back
to it.

```nim
proc material3*(name: string; c: Color; metallic = 0.0; roughness = 0.5;
                glow = 0.0): Material3
```

A material of one color: paint (`metallic` 0), metal (1); polished
(`roughness` 0) to chalky (1); `glow` 0..1, the light it gives in its
own color (a gold coin that shines). Its index in `scene.materials`
goes in a mesh's `material`.

```nim
proc render3d*(scene: Scene3; cam: Camera3; w, h: int; background = Color()): Bitmap
```

The scene seen by `cam`, `w` x `h` pixels (to save with `encodePng`),
on `background` (else the scene's). Labels are not in it.

## Models: parts and clips

A model's parts are nodes the app finds by name and moves, turns, hides and tints; its clips play. Models come from Blender and every 3D tool as glTF (`loadGltf` in `retroui/gltf`; a `.blend` through Blender: `loadScene`, or once with `retrokit model`), or are made in code. The picture is a car made in code, its door's clip half played.

| Normal | Dark scheme |
|---|---|
| ![Models: parts and clips, normal](../controls/model3d-normal.png) | ![Models: parts and clips, dark scheme](../controls/model3d-dark-scheme.png) |

```nim
var car3d = carScene()
var car3dCam = camera3(yaw = 35, pitch = 18)
fitView(car3d, car3dCam)
car3d.seekAnimation("DoorOpen", 0.6)

view3d(car3d, car3dCam, height = 240)
```

**API**

```nim
proc play*(scene: var Scene3; name = ""; loop = true; speed = 1.0)
```

Plays clip `name` ("" the first) from its start, over and over with
`loop`; `animate` moves it on each frame.

```nim
proc stop*(scene: var Scene3; name = "")
```

Stops clip `name` (every clip: "") where it is.

```nim
proc isPlaying*(scene: Scene3; name = ""): bool
```

Clip `name` (any: "") is playing.

```nim
proc animate*(scene: var Scene3; seconds: float): bool {.discardable.}
```

Moves the clips playing on by `seconds` (the time since the last
frame); true while one plays (keep the frames coming: `wakeIn`).

```nim
proc seekAnimation*(scene: var Scene3; name: string; seconds: float)
```

The model as clip `name` has it at `seconds` (a slider scrubbing it).

```nim
proc animationNames*(scene: Scene3): seq[string]
```

The model's clips ("DoorOpen", "WheelsTurn"...).

```nim
proc nodeNames*(scene: Scene3): seq[string]
```

The names of the model's parts (to find what to move: "Wheel_FL"...).

```nim
proc setVisible*(scene: var Scene3; node: string; visible: bool)
```

Shows or hides a part (with what is in it: a door, the hood, a wheel).

```nim
proc tint*(scene: var Scene3; node: string; c: Color)
```

A part (and what is in it) in color `c` (alpha 0: its own colors
again) -- the body of the car in the customer's choice.

```nim
proc turnNode*(scene: var Scene3; node: string; axis: Vec3; degrees: float)
```

Turns a part about `axis` (in its parent's directions) by `degrees`
more (a wheel rolling, a door opening).

```nim
proc moveNode*(scene: var Scene3; node: string; by: Vec3)
```

Moves a part by `by` (in its parent's directions).

```nim
proc recolor*(scene: var Scene3; material: string; c: Color)
```

A material's color (by its name: "CarPaint") changed for every part
that has it.

```nim
proc findNode*(scene: Scene3; name: string): int
```

The node called `name` (-1: none); the first of that name.

```nim
proc newNode*(name = ""; parent = -1): Node3
```

A part with nothing in it yet, in its place (add it with `addNode`).

```nim
proc addNode*(scene: var Scene3; n: Node3): int {.discardable.}
```

Puts `n` in the scene (under its `parent`); its index.

```nim
proc loadGltf*(path: string): Scene3
```

The model in `path` (`.glb` or `.gltf`); `GltfError` when it cannot
be read, `IOError` when the file cannot.

```nim
proc loadScene*(path: string): Scene3
```

Any model as a scene: `.glb`, `.gltf`, `.blend` (through Blender), and
`.obj`, `.stl` (one mesh, centered, 2 units across). (0.99.37: `loadModel3` before.)

```nim
proc toGlb*(scene: Scene3): string
```

The scene as a `.glb`: its meshes, their materials' colors (no
pictures), its nodes and clips.

```nim
proc view3dOnGpu*(key = ""): bool
```

The 3D view `key`'s last picture was drawn by the GPU.

```nim
proc view3dPicture*(key = ""): Bitmap
```

The last picture the 3D view `key` showed (device pixels), drawn by the
CPU or by the GPU (read back from it): a screenshot of the model.
Nil before it was shown. Call it in a frame (after the view).

## bars3d

A 3D bar chart, shown in a `view3d`.

| Normal | Dark scheme |
|---|---|
| ![bars3d, normal](../controls/bars3d-normal.png) | ![bars3d, dark scheme](../controls/bars3d-dark-scheme.png) |

```nim
view3d(barsScene, barsCam, height = 240)
```

**API**

```nim
proc bars3d*(values: openArray[seq[float]]; rowLabels: openArray[string] = [];
             colLabels: openArray[string] = []; colors: openArray[Color] = [];
             showValues = false): Scene3
```

A 3D bar chart: `values[row][col]` stand as bars on a floor, a row of
bars per series (front to back), one color per row (`colors`, else the
kit's), labels along the sides and, with `showValues`, on the bars.
Negative values go down. Pair it with `fitView`.

---

[The guide](../controls.md) · Before: [Planning and dashboards](planning-and-dashboards.md) · Next: [HTML, Markdown and rich text](html-markdown-and-rich-text.md)
