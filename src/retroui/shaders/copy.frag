#version 450
// A scrolled view's pixels moved where the last frame is (0.99.3): what is there copied as it is --
// its alpha too --, the rows uOff away.
layout(set = 0, binding = 0) uniform texture2D uTex;
layout(set = 0, binding = 4) uniform sampler uTexS;
layout(push_constant) uniform P { vec2 uOff; vec2 uSize; } p;
layout(location = 0) out vec4 fragColor;
void main() {
  fragColor = texture(sampler2D(uTex, uTexS), (floor(gl_FragCoord.xy) - p.uOff + 0.5) / p.uSize);
}
