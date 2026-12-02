// tests/web/glue/webglue.nim's script: put in webcheck's page by retroweb (the app imports the
// package); a call answered, an event posted a moment later, an element for glueView.
Retro.glue.register("test.Glue", {
  echo(s) {
    setTimeout(() => Retro.glue.post("webglue", "echoed", s + "!"), 20);
    return "page:" + s;
  },
});
{
  const box = document.createElement("div");
  box.id = "webglue-box";
  box.style.background = "#2a6";
  Retro.glue.view("box", box);
}
