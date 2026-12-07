#version 450
// The frame's rectangles: a colour, a mask, the colour atlas, a picture, the 3.1 patterns, a disc.
// Colours in 16-bit floats where the GPU has them, the places it reads in 32 (0.99.4).
precision mediump float;
layout(set = 0, binding = 0) uniform texture2D uMask;
layout(set = 0, binding = 1) uniform texture2D uColor;
layout(set = 0, binding = 2) uniform texture2D uBitmap;
layout(set = 0, binding = 4) uniform sampler uMaskS;
layout(set = 0, binding = 5) uniform sampler uColorS;
layout(set = 0, binding = 6) uniform sampler uBitmapS;
layout(location = 0) in highp vec2 vUv;
layout(location = 1) in highp vec2 vPos;
layout(location = 2) in vec4 vCol;
layout(location = 3) in vec4 vMode;
layout(location = 0) out vec4 fragColor;
void main() {
  float m = vMode.x;
  if (m < 0.5) {
    fragColor = vCol;
  } else if (m < 1.5) {
    fragColor = vec4(vCol.rgb, vCol.a * texture(sampler2D(uMask, uMaskS), vUv).a);
  } else if (m < 2.5) {
    vec4 t = texture(sampler2D(uColor, uColorS), vUv).bgra;
    fragColor = vec4(t.rgb, t.a * vCol.a);
  } else if (m < 3.5) {
    vec4 t = texture(sampler2D(uBitmap, uBitmapS), vUv).bgra;
    fragColor = vec4(t.rgb * (1.0 - vCol.rgb), t.a * vCol.a);
  } else if (m < 4.5) {
    // (the pixel's own place, from the top left, as the CPU counts: not the fragment's
    // coordinates, whose rows an API may count from either end)
    // (mod written out: Wine's HLSL compiler takes no function of several overloads, 0.99.6)
    vec2 q = floor(vPos / vMode.y);
    float s = q.x + q.y;
    if (s - 2.0 * floor(s / 2.0) > 0.5) discard;
    fragColor = vCol;
  } else if (m < 5.5) {
    float s = floor(vUv.x) + floor(vUv.y) + vMode.y;
    float t = s - 8.0 * floor(s / 8.0);
    fragColor = t < 4.0 ? vec4(0.0, 0.0, 0.0, 1.0) : vec4(1.0, 1.0, 1.0, 1.0);
  } else if (m < 6.5) {
    float s = floor(vUv.x) + floor(vUv.y);
    if (s - 2.0 * floor(s / 2.0) > 0.5) discard;
    fragColor = vCol;
  } else {
    // (0.99.9: a disc or a ring -- vUv the place from its middle, device pixels; its radius in
    // sixteenths of one, its hole's a 255th of it -- as the CPU's `circleMaskInto`)
    highp float r = (vMode.z * 256.0 + vMode.w) / 16.0;
    highp float d = length(vUv);
    float a = clamp(r - d + 0.5, 0.0, 1.0);
    if (vMode.y > 0.5) a *= clamp(d - r * vMode.y / 255.0 + 0.5, 0.0, 1.0);
    fragColor = vec4(vCol.rgb, vCol.a * a);
  }
}
