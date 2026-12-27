# Charts

[The guide](../controls.md) · Before: [Files](files.md) · Next: [Planning and dashboards](planning-and-dashboards.md)

`chart` draws 21 kinds of business chart from a few lines, or straight from
a CSV table. Every chart has round axis numbers, a legend (click an entry to
hide its series), a tooltip (the mouse, a tap or the arrows), and numbers as
money, shares or 1.2K (`NumFormat`). `exportPng` saves one as a picture.

## chart

A chart of series over labels. `ev.clicked` and `ev.index` tell which bar, point or slice was clicked (or picked with Enter).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![chart, normal](../controls/chart-normal.png) | ![chart, touch screen](../controls/chart-touch-screen.png) | ![chart, dark scheme](../controls/chart-dark-scheme.png) |

More states:

| Keyboard focus | Mouse over |
|---|---|
| ![chart, keyboard focus](../controls/chart-keyboard-focus.png) | ![chart, mouse over](../controls/chart-mouse-over.png) |

```nim
chart("Sales by month", chBar, chMonths, [
    series("2025", [120.0, 150, 90, 180, 210, 250]),
    series("2026", [140.0, 170, 130, 190, 240, 280])], height = dp(220))
```

**API**

```nim
proc chart*(title: string; kind: ChartKind; labels: openArray[string];
            series: openArray[Series]; height = 0; w = 0;
            opts = ChartOpts()): ChartEvent {.discardable.}
```

A chart of `series` over `labels`, with everything a reader expects:
round axis numbers, a legend (click an entry to hide that series), a
tooltip (the mouse, a tap, or Left / Right once the chart has the
focus), click events. `height` in pixels (0: a good height for the
screen, -1: the room left); `opts` for the rest (its title is
`title`).

```nim
proc chart*(kind: ChartKind; labels: openArray[string]; series: openArray[Series];
            opts: ChartOpts; height = 0; w = 0): ChartEvent {.discardable.}
```

`chart` with every option in `opts`.

```nim
proc chart*(title: string; kind: ChartKind; t: DataTable; labelCol: string;
            valueCols: openArray[string]; height = 0; w = 0;
            opts = ChartOpts()): ChartEvent {.discardable.}
```

A chart of a table's columns: the labels from `labelCol`, the values
from `valueCols` (see `tableSeries`):
`chart("Sales", chBar, readCsv("sales.csv"), "Month", ["2025", "2026"])`.
(0.99.27) Read into labels and numbers only when the table's cells change.

```nim
proc series*(name: string; values: openArray[float]; color = Color()): Series
```

A series of values, one per label.

```nim
proc lineSeries*(name: string; values: openArray[float]; color = Color()): Series
```

A series a combo chart draws as a line on its right axis.

```nim
proc xySeries*(name: string; xs, ys: openArray[float]; sizes: openArray[float] = [];
               color = Color()): Series
```

Points for scatter and bubble charts.

```nim
proc ohlcSeries*(name: string; opens, highs, lows, closes: openArray[float];
                 color = Color()): Series
```

Prices for candlesticks.

## A combo chart

Bars, and a line on a second axis with its own number format. `ChartOpts` sets the titles, axis names, legend, data labels, ranges, bands and colors.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![A combo chart, normal](../controls/chartcombo-normal.png) | ![A combo chart, touch screen](../controls/chartcombo-touch-screen.png) | ![A combo chart, dark scheme](../controls/chartcombo-dark-scheme.png) |

```nim
chart(chCombo, chMonths, [series("Revenue", [120.0, 150, 90, 180, 210, 250]), lineSeries(
    "Margin", [0.21, 0.25, 0.18, 0.27, 0.3, 0.33])], ChartOpts(
    title: "Revenue and margin", format: NumFormat(prefix: "$", suffix: "K"),
    format2: NumFormat(percent: true), dataLabels: false), height = dp(220))
```

## gauge

One value on a dial, with a target and bands.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![gauge, normal](../controls/gauge-normal.png) | ![gauge, touch screen](../controls/gauge-touch-screen.png) | ![gauge, dark scheme](../controls/gauge-dark-scheme.png) |

```nim
gauge("Sales vs target", 78, hi = 100, target = 90,
      format = NumFormat(suffix: "%"), height = dp(180))
```

**API**

```nim
proc gauge*(title: string; value: float; lo = 0.0; hi = NaN; target = NaN;
            format = NumFormat(); height = 0; w = 0): ChartEvent {.discardable.}
```

A dial showing `value` (with a `target` mark) from `lo` to `hi`.

```nim
proc gauge*(title: string; value: float; lo, hi: float; bands: openArray[Band];
            ticks = true; boundLabels = true; valueStyle = TextStyle();
            height = 0; w = 0): ChartEvent {.discardable.}
```

A dial in bands: a half circle from `lo` to `hi` in the bands'
colours, a needle at `value` (NaN: none yet; it glides when the value
changes), the number under it in `valueStyle` and the name of the band
it is in. `ticks`: small marks along the bands; `boundLabels`: the
bounds' numbers round the dial. A band's `sweep` gives it more of the
dial than its numbers would (a narrow range that matters). `title`
names it for screen readers. In the Glass look (0.88) and Harmony (0.99.32, flat): the
bands round-ended arcs apart, the value's lit, a knob on the arc, the number in light
numerals inside it (`ticks` unused). Harmony's bands of no colour: the scheme's good, warn
and bad.

## gauge in bands, rangeBar

A dial in bands of your own, each with its name: the needle at the value, the number and the band it is in under it. The bands take the scheme's state colours by turn unless they name their own; `sweep` gives a band more of the dial than its numbers would. `rangeBar` is the same bands as a bar of cells, a marker over the value's; `bandOf` says which band a value is in.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![gauge in bands, rangeBar, normal](../controls/gaugebands-normal.png) | ![gauge in bands, rangeBar, touch screen](../controls/gaugebands-touch-screen.png) | ![gauge in bands, rangeBar, dark scheme](../controls/gaugebands-dark-scheme.png) |

```nim
let air = [Band(upTo: 50, label: "Good"), Band(upTo: 100, label: "Moderate"),
           Band(upTo: 150, label: "Poor"),
           Band(upTo: 300, label: "Bad", sweep: 30)]
gauge("Air quality", 72, 0, 300, air, height = dp(200))
rangeBar(air, 72, 0)
```

**API**

```nim
proc bandOf*(bands: openArray[Band]; value: float): int
```

The band `value` is in (-1: `value` is not a number, or there is none).

```nim
proc rangeBar*(bands: openArray[Band]; value: float; lo: float; h = 0)
```

A bar of ranges: a coloured cell a band with its name and its numbers,
and a marker over the one `value` is in (NaN: none). The cells are the
bands' colours made pale, so their text reads. In the Glass look (0.88) and Harmony
(0.99.32): rounded cells apart, tinted, the value's in its own colour.

## barChart, lineChart, pieChart

The quick ones: a list of numbers as bars, lines or slices, in one call.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![barChart, lineChart, pieChart, normal](../controls/simplecharts-normal.png) | ![barChart, lineChart, pieChart, touch screen](../controls/simplecharts-touch-screen.png) | ![barChart, lineChart, pieChart, dark scheme](../controls/simplecharts-dark-scheme.png) |

```nim
row([-1, -1, -1]):
  barChart([12.0, 18, 9, 22], ["Q1", "Q2", "Q3", "Q4"], title = "Orders")
  lineChart([@[3.0, 5, 4, 7, 6], @[2.0, 3, 5, 4, 6]], ["M", "T", "W", "T", "F"],
            ["Sohar", "Muscat"], title = "Guests")
  pieChart([45.0, 30, 25], ["Rooms", "Food", "Spa"], title = "Revenue")
```

**API**

```nim
proc barChart*(values: openArray[float]; labels: openArray[string] = [];
               title = ""; w = 0; h = 0; colors: openArray[Color] = [])
```

Vertical bars, one per value, with a labeled axis (see `chart` for more).
`h`: its height in pixels (`dp(120)`: 120 design pixels); 0, 170
design pixels.

```nim
proc lineChart*(series: openArray[seq[float]]; labels: openArray[string] = [];
                names: openArray[string] = []; title = ""; w = 0; h = 0)
```

One line per series over the same x points (see `chart` for more).
`h`: as `barChart`'s.

```nim
proc pieChart*(values: openArray[float]; labels: openArray[string] = [];
               title = ""; w = 0; h = 0)
```

Slices of a circle, with a legend of shares (see `chart` for more).
`h`: as `barChart`'s.

## ChartOpts: stepped lines, a donut's gaps

`stepped`: a line (or an area) as steps, each value held until the next -- a price, a level, a plan. `sliceGap`: the gap between a pie's or a donut's slices, in pixels (0.99.35).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![ChartOpts: stepped lines, a donut's gaps, normal](../controls/steppedchart-normal.png) | ![ChartOpts: stepped lines, a donut's gaps, touch screen](../controls/steppedchart-touch-screen.png) | ![ChartOpts: stepped lines, a donut's gaps, dark scheme](../controls/steppedchart-dark-scheme.png) |

```nim
row([-1, -1]):
  discard chart(chLine, ["Jan", "Feb", "Mar", "Apr", "May", "Jun"],
                [series("Rate", [2.0, 2.0, 2.5, 2.5, 3.25, 3.0])],
                ChartOpts(stepped: true, title: "The rate", legend: laNone))
  discard chart(chDonut, ["Rooms", "Food", "Spa"],
                [series("Revenue", [45.0, 30, 25])],
                ChartOpts(sliceGap: 5, title: "Revenue"))
```

## The 21 kinds of chart

Every kind from one CSV table: `chart(title, kind, table, labelColumn, valueColumns)`. `readCsv` reads a file (comma, semicolon or tab; quotes; a BOM); `writeCsv` saves one.

| Normal |
|---|
| ![The 21 kinds of chart, normal](../controls/chartkinds-normal.png) |

```nim
adaptive(230):
  for k in ChartKind:
    card($k):
      chart("", k, salesTable, "Month", kindCols(k), height = dp(150))
```

**API**

```nim
proc parseCsv*(text: string; sep = '\0'; header = true): DataTable
```

Reads CSV text: fields separated by `sep` (`'\0'`: `,`, `;` or tab,
whichever the first line has most of), quoted fields with `""` and
line breaks in them, CRLF or LF lines, a byte-order mark. The first
row is the header (`header` false, or a first row of numbers only: the
columns are named "Column 1"...). Huge inputs are cut short.

```nim
proc readCsv*(path: string; sep = '\0'; header = true): DataTable
```

The CSV file `path` as a table (see `parseCsv`); `error` tells why
when it cannot be read (it never raises).

```nim
proc writeCsv*(path: string; t: DataTable; sep = ','; header = true): bool
```

Saves the table to the CSV file `path` (see `toCsv`); false when it
cannot be written (it never raises).

```nim
proc toCsv*(t: DataTable; sep = ','; header = true): string
```

The table as CSV text: the headers first (`header` false: without
them), then each row; CRLF line ends, which every spreadsheet reads.
`parseCsv` reads it back to the same table.

```nim
proc csvLine*(cells: openArray[string]; sep = ','): string
```

One CSV line (no line break at its end) of `cells`, each quoted as
`csvField` says.

```nim
proc csvField*(s: string; sep = ','): string
```

`s` as one CSV field: in quotes (its `"` doubled) when it has `sep`,
a quote, a line break or spaces at either end; as it is otherwise.

```nim
proc tableSeries*(t: DataTable; kind: ChartKind; cols: openArray[int]): seq[Series]
```

The columns `cols` of a table as the series `kind` takes: one series
per column for most kinds; x, y (and size) for scatter and bubbles;
open, high, low, close for candlesticks; values and targets for
bullets.

```nim
proc exportPng*(r: Rect; path: string)
```

Saves the part `r` of the window -- a chart: `ui.lastRect` right after
it -- as the PNG file `path`, as it is drawn on the next frame (without
tooltips); `exportResult` tells when it is written.

## liveGraph

A task manager's graph: the last values, the newest at the right, on a grid that moves with them. Give it a number that grows by one with each new value: the picture is kept and moved a step, only the new part drawn -- a frame costs a copy, however many values (retroui/sysmon reads the numbers).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![liveGraph, normal](../controls/livegraph-normal.png) | ![liveGraph, touch screen](../controls/livegraph-touch-screen.png) | ![liveGraph, dark scheme](../controls/livegraph-dark-scheme.png) |

```nim
var lgValues: seq[float]
for i in 0 ..< 60:
  lgValues.add 35 + 25 * sin(i.float / 4) + float((i * 37) mod 11)

liveGraph("guide", lgValues, 60, h = 100, label = "% Utilization",
          caption = "60 seconds")
```

**API**

```nim
proc liveGraph*(key: string; values: openArray[float]; version: int; maxValue = 100.0;
                w = 0; h = 0; color = Color(); step = 0; label = ""; caption = "";
                fillUnder = false)
```

A graph of the last `values` (the newest at the right) that moves left
as values come, on a grid that moves with it -- the processor's graph
of a task manager: black, a dark green grid, a green line (`color`
another). `key` names the graph (its picture is kept); `version` grows
by one with each new value (a sample's number): the graph is drawn
whole once, then only moved a step and its new part drawn, so a frame
costs a copy of the picture whatever the number of values. `maxValue`
is the top; `step` the design pixels between two values (0: the width
over 60 values); `label` and `caption` are written over it, top left
and top right; `fillUnder` fills below the line with its color, darker.
`w` 0 fills the width; `h` 0 is 80 design pixels.

## graphView

A graph that lays itself out (`retroui/forcegraph`): nodes push each other away and keep out of each other's room, links pull their ends to a length, a gentle pull to the middle -- it moves until it settles, frames asked for only meanwhile. Dots with their labels, or boxes (`look = nlBox`, a mind map); a node clicked is selected, dragged it stays where it is held while the others make room. `ForceGraph` (`retroui/forcelayout`) is the layout alone: `settle` lays one out with no window (Retro Board's Tidy Up by Arrows).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![graphView, normal](../controls/graphview-normal.png) | ![graphView, touch screen](../controls/graphview-touch-screen.png) | ![graphView, dark scheme](../controls/graphview-dark-scheme.png) |

```nim
var gvGraph = newForceGraph()
let gvKit = gvGraph.addNode("kit", "Retro Nim UI", group = 0)
for app in ["Mail", "Atelier", "Board", "Files", "DNS"]:
  gvGraph.link(gvKit, gvGraph.addNode(app, app, group = 1))
gvGraph.settle()
var gvSel = -1

discard graphView(gvGraph, 200, gvSel)
```

**API**

```nim
template graphView*(g: var ForceGraph; h: int; sel: var int; look = nlDot; key = ""): GraphEvent
```

A graph laid out by its forces, as wide as the room and `h` pixels high: links as lines,
nodes as dots with their labels (`nlDot`) or as boxes (`nlBox`: a mind map), the whole of
it fitted in the box. It moves until it settles, frames asked for only meanwhile. A node
clicked is selected (`sel`); dragged, it stays where it is let go while it is held and
the others make room. Each call is its own view, by where it is in the code (`key` in a
loop).

```nim
template graphView*(g: var ForceGraph; h: int; look = nlDot; key = ""): GraphEvent
```

`graphView` without a node kept selected.

```nim
proc newForceGraph*(linkLength = 40.0; push = 30.0; pull = 0.05): ForceGraph
```

An empty graph.

```nim
proc addNode*(scene: var Scene3; n: Node3): int {.discardable.}
```

Puts `n` in the scene (under its `parent`); its index.

```nim
proc link*(caption: string; enabled = true; url = ""): bool {.discardable.}
```

Underlined clickable text; true when clicked (or Enter/Space). In `linkStyle` (0.99.43): its
`ink`, `selectedInk` under the pointer, its `text`. `url` (0.99.48): opened by itself when it
is clicked -- `link("The manual", url = "https://...")` --, and in a web page a real link, with
the browser's menu for it.

```nim
proc settle*(g: var ForceGraph; most = 600)
```

Steps until it has settled (no more than `most`): laid out now, without a window.

```nim
proc step*(g: var ForceGraph)
```

One step of the layout: links pull, nodes push their neighbours, the middle pulls; each
node moves by its speed, which slows.

```nim
proc reheat*(g: var ForceGraph; alpha = 1.0)
```

Moving again (a node or a link added, a node moved): it settles anew.

```nim
proc moveNode*(scene: var Scene3; node: string; by: Vec3)
```

Moves a part by `by` (in its parent's directions).

```nim
proc setRoom*(g: var ForceGraph; i: int; w, h: float)
```

Node `i` takes a box `w` x `h` (its label's, a box's): others are kept out of it.
(`graphView` sets it from what it draws.)

## assistantPanel

An assistant in any app (`retroui/assistant`): a conversation with your own AI service (`retroui/aichat` -- any OpenAI-compatible one, a local Ollama or LM Studio, or Anthropic's), which does things with the app's tools -- each a Nim proc with its arguments -- and asks first when a tool changes something (Allow, Allow All, Don't). `uiTools` lets it work the app's own controls by their names; `publishTools` offers the app's tools to agents outside it too (`retrokit mcp`). Its words read as Markdown. Each tool it used is one line: the tool's `label` and what it said, cut to a line (`toolLine`); `bubbles = true` shows the messages in a phone's bubbles and the service at work as three dots rising (`typingBubble`, `doingNow`). Anthropic's answers come as they are written (`stream`, `partialAnswer`).

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![assistantPanel, normal](../controls/assistant-normal.png) | ![assistantPanel, touch screen](../controls/assistant-touch-screen.png) | ![assistantPanel, dark scheme](../controls/assistant-dark-scheme.png) |

```nim
var asChat = newAiChat(AiSettings(kind: akOpenAi, url: "http://localhost:11434/v1/chat/completions",
                                  model: "llama3.1"))
asChat.messages = @[AiMessage(role: arUser, text: "Put a title on it"), AiMessage(
    role: arAssistant, calls: @[AiCall(id: "1", name: "add_text", state: acDone, result: "added a type layer, \"Summer Sale\"")]), AiMessage(
    role: arAssistant,
    text: "I put **Summer Sale** at the top, in Dastkhat Bold."), AiMessage(
    role: arUser, text: "and a red circle behind it?"), AiMessage(
    role: arAssistant, calls: @[AiCall(id: "2", name: "add_shape",
                                       state: acAsking, args: %*{
    "kind": "ellipse", "fill": "#d02020", "w": 300, "h": 300})])]
asChat.state = ciConfirm

assistantPanel(asChat, height = 300)
```

**API**

```nim
proc newAiChat*(s: AiSettings; system = ""; tools: openArray[AiTool] = []): AiChat
```

A conversation with the service `s` (none connected: `send` says so).

```nim
proc aiTool*(name, description: string; params: openArray[AiParam];
             run: proc (args: JsonNode): string {.closure.}; confirm = false; label = ""): AiTool
```

A tool done at once: `run` returns what it did (or why it could not), in words. `label`: what
`assistantPanel` shows it did (0.99.42).

```nim
proc aiToolLater*(name, description: string; params: openArray[AiParam];
                  start: proc (args: JsonNode; done: proc (text: string) {.closure.}) {.closure.};
                  confirm = false; label = ""): AiTool
```

A tool whose work ends in a later frame: it says what it did through `done`. `label`: what
`assistantPanel` shows it did (0.99.42).

```nim
proc param*(name, kind, description: string; choices: openArray[string] = [];
            optional = false): AiParam
```

A tool's argument: `kind` "string", "number", "integer", "boolean", "object" (any names in it) or
"array" (of objects).

```nim
proc send*(c: WebCall; value: JsonNode)
```

One value of a stream: the page's `retro.stream` gets it (its callback);
`finish` ends it.

```nim
proc allow*(c: AiChat; always = false)
```

The tool waiting for the user runs (`always`: those after it too, this conversation).

```nim
proc deny*(c: AiChat)
```

The tool waiting for the user does not run: the service is told so.

```nim
proc uiTools*(): seq[AiTool]
```

Tools that let the service see and work the app's own controls, by the names a screen
reader reads (`retroui/drive`): the controls listed, a click, typing, a key, a value set.
Those that change something ask first. Any app has them -- an assistant for an app that
has no tools of its own.

```nim
proc commandTool*(commands: seq[string]; run: proc (command: string) {.closure.};
                  name = "run_command"): AiTool
```

A tool that runs one of the app's menu commands by its name (`commands`: those the
service may use) -- what the AI Connector's Ask did in one tool.

```nim
proc publishTools*(tools: openArray[AiTool])
```

Offers `tools` to AI agents outside the app as well: through the driver (an app started
with RETRO_DRIVE; `retrokit mcp PORT` makes them an MCP server's tools), each run on the
UI thread as the app's own assistant runs it. (`confirm` is the app's own assistant's: an
agent's program asks its user before a tool runs, as MCP's do.)

```nim
proc toolLine*(c: AiChat; k: AiCall): string
```

(0.99.42) A tool's call in one short line, as `assistantPanel` shows it: its `label` (else its
name in words), and what it said -- its first line, cut at 80 letters. A tool that read
pages of data for the service shows a line, not the pages.

```nim
proc doingNow*(c: AiChat): string
```

(0.99.42) What the service is doing, in a few words: the tool running ("Read the rates..."),
reading what its tools gave, else "Thinking...".

## aiServiceForm

This device's own model (`retroui/devicemodel`, `retroui/llm`): a model the app runs itself -- BitNet b1.58's ternary weights, Qwen3 -- as one more AI service (`akDevice`): the assistant, a summary, a text made shorter, with nothing sent anywhere. `aiServiceForm` is the AI Connector's form (the kind of service; its address, model and key, or the model on this device), `modelStoreDialog` the window that downloads models when asked (`retroui/modelstore`: the size, the license, Cancel, the checksum checked, Delete), kept outside the app. `retroui/meaning` finds texts by what they mean, with an embedding model.

| Normal | Touch screen | Dark scheme |
|---|---|---|
| ![aiServiceForm, normal](../controls/devicemodel-normal.png) | ![aiServiceForm, touch screen](../controls/devicemodel-touch-screen.png) | ![aiServiceForm, dark scheme](../controls/devicemodel-dark-scheme.png) |

```nim
modelsDir = getTempDir() / "retroui-shot-models"
createDir(modelsDir)
let qm = storeModel("qwen3-1.7b")
writeFile(modelPath(qm), "")
writeFile(modelPath(qm) & ".ok", qm.sha256)
var dmS = AiSettings(kind: akDevice, url: modelPath(qm))
var dmOpen = false

aiServiceForm(dmS, dmOpen)
```

**API**

```nim
proc aiServiceForm*(s: var AiSettings; openModels: var bool; labelW = 100): bool {.discardable.}
```

The AI Connector's form: the kind of service (`AiKind`), then its address, model and key --
or, the device's own, which installed model (and Models..., which sets `openModels`: the
app shows `modelStoreDialog`). True when something changed.

```nim
proc modelStoreDialog*(open: var bool; uses: set[ModelUse] = {muChat, muEmbed};
                       onChange: proc () {.closure.} = nil)
```

The models window: each of the store's models of `uses` with what it is, its maker and
license, its size, and Download (Cancel while it comes, and how far it is) or Delete.
`onChange` runs when one is installed or taken away.

```nim
proc deviceModelPicker*(path: var string; use = muChat; w = 0): bool {.discardable.}
```

A list of the installed models of `use` (and GGUF files put in the folder by hand) to
choose one; `path` its file. True when the choice changed.

```nim
proc getModel*(m: StoreModel; onDone: proc () {.closure.} = nil)
```

Downloads `m` on a worker (`retroui/jobs`) -- each of its files -- going on from what a
stopped one left, then checks each file's checksum: a damaged file is taken away; files
that are members of an archive are taken out of it, and the archive let go of.
`downloading`, `progressOf` and `errorOf` say how it goes; `onDone` runs on the UI thread
when it ends.

```nim
proc loadLlm*(path: string): Llm
```

The model in the GGUF file at `path`. Raises `LlmError` (or `GgufError`) when it is not one
run here: its architecture, or a kind of weights.

```nim
proc deviceAsk*(path, system, user: string; maxTokens = 512; temperature = 0.3;
                onDone: proc () {.closure.} = nil): Job[string]
```

One answer of the model at `path` to `user` (`system` first), on a worker: a summary, a
text made shorter. The job's value is the answer's words.

```nim
proc openMeaningIndex*(path, model: string): MeaningIndex
```

The index kept at `path` for the embedding model at `model` (another model's, or none
there: an empty one).

---

[The guide](../controls.md) · Before: [Files](files.md) · Next: [Planning and dashboards](planning-and-dashboards.md)
