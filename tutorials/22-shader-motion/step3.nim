#> frames(30)
#> shot("22-shader-motion--step3")
import retroui, retroui/svganim
import retroui/svgimport

# an SVG that moves by itself (its own <animate>): a file a designer made, here in the code
const Spinner = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100">
  <circle cx="50" cy="50" r="40" fill="none" stroke="#dde" stroke-width="10"/>
  <circle cx="50" cy="50" r="40" fill="none" stroke="#3a7" stroke-width="10"
          stroke-dasharray="60 200">
    <animateTransform attributeName="transform" type="rotate" from="0 50 50" to="360 50 50"
                      dur="1.2s" repeatCount="indefinite"/>
  </circle>
</svg>"""
let spinner = parseSvgAnimation(Spinner)      # readSvgAnimation("spinner.svg") for a file

app "From a file", 300, 220:
  label "Loading the songs..."
  svgAnimation(spinner, 120, 120)             # frames only while it can be seen
