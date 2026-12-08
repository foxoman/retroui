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
layout(location = 4) in highp vec4 vShape;
layout(location = 0) out vec4 fragColor;

// (0.99.11: the shapes drawn exactly, each as the CPU works it out -- gfx.nim's `bandCover`,
// `roundCover`, `softCover`, `lineCover`, `arcCover` -- from the same numbers)
highp float bandCover(highp float t, highp float h) {
  return clamp(min(t + 0.5, h) - max(t - 0.5, -h), 0.0, 1.0);
}
highp float roundCover(highp vec2 l, highp vec2 h, highp float rad, bool sq) {
  if (rad > 0.0 && abs(l.x) > h.x - rad && abs(l.y) > h.y - rad) {
    highp float dx = abs(l.x) - (h.x - rad);
    highp float dy = abs(l.y) - (h.y - rad);
    if (sq) {
      highp float ax = dx / rad;
      highp float ay = dy / rad;
      return clamp(rad - rad * sqrt(sqrt(ax * ax * ax * ax + ay * ay * ay * ay)) + 0.5, 0.0, 1.0);
    }
    return clamp(rad - sqrt(dx * dx + dy * dy) + 0.5, 0.0, 1.0);
  }
  return bandCover(l.x, h.x) * bandCover(l.y, h.y);
}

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
  } else if (m < 7.5) {
    // (0.99.9: a disc or a ring -- vUv the place from its middle, device pixels; its radius in
    // sixteenths of one, its hole's a 255th of it -- as the CPU's `circleMaskInto`)
    highp float r = (vMode.z * 256.0 + vMode.w) / 16.0;
    highp float d = length(vUv);
    float a = clamp(r - d + 0.5, 0.0, 1.0);
    if (vMode.y > 0.5) a *= clamp(d - r * vMode.y / 255.0 + 0.5, 0.0, 1.0);
    fragColor = vec4(vCol.rgb, vCol.a * a);
  } else if (m < 8.5) {
    // (0.99.11: a rectangle with rounded corners -- vUv from its middle, vShape its half sizes,
    // its corners, its frame's width or its blur; the mode's byte: smooth 1, frame 2, soft 4,
    // hollow 8 -- as the CPU's `roundAt`)
    highp vec2 h = vShape.xy;
    highp float rad = vShape.z;
    float f = vMode.y;
    bool hollow = f > 7.5;
    if (hollow) f -= 8.0;
    bool soft = f > 3.5;
    if (soft) f -= 4.0;
    bool frame = f > 1.5;
    if (frame) f -= 2.0;
    bool sq = f > 0.5;
    highp float v;
    if (soft) {
      highp float dx = abs(vUv.x) - (h.x - rad);
      highp float dy = abs(vUv.y) - (h.y - rad);
      highp float ox = max(dx, 0.0);
      highp float oy = max(dy, 0.0);
      highp float d = sqrt(ox * ox + oy * oy) + min(max(dx, dy), 0.0) - rad;
      highp float t = clamp((d + vShape.w / 2.0) / vShape.w, 0.0, 1.0);
      v = (t <= 0.0 && hollow) ? 0.0 : 1.0 - t * t * (3.0 - 2.0 * t);
    } else {
      v = roundCover(vUv, h, rad, sq);
      if (frame && v > 0.0)
        v = max(0.0, v - roundCover(vUv, h - vec2(vShape.w, vShape.w), max(0.0, rad - vShape.w), sq));
    }
    fragColor = vec4(vCol.rgb, vCol.a * floor(v * 255.0 + 0.5) / 255.0);
  } else if (m < 9.5) {
    // (0.99.11: a thick line -- vUv along and across from its middle, vShape its half length and
    // half width -- as the CPU's `lineCover`)
    highp float v = bandCover(vUv.x, vShape.x) * bandCover(vUv.y, vShape.y);
    fragColor = vec4(vCol.rgb, vCol.a * floor(v * 255.0 + 0.5) / 255.0);
  } else if (m < 10.5) {
    // (0.99.11: an arc -- vUv from its middle, turned so its middle point is on the right; vShape
    // its radius, half width, half turn and round ends -- as the CPU's `arcCover`)
    highp float len = length(vUv);
    highp float v = bandCover(len - vShape.x, vShape.y);
    if (vShape.z < 3.1415) {
      highp float sg = vUv.y < 0.0 ? -1.0 : 1.0;
      if (vShape.w > 0.5) {
        if (vUv.x < len * cos(vShape.z)) {      // (past its end: |angle| > its half turn, no atan2 -- Wine's HLSL has none)
          highp float ex = vShape.x * cos(vShape.z) - vUv.x;
          highp float ey = sg * vShape.x * sin(vShape.z) - vUv.y;
          v = clamp(vShape.y - sqrt(ex * ex + ey * ey) + 0.5, 0.0, 1.0);
        }
      } else {
        v *= clamp(0.5 + vUv.x * sin(vShape.z) - vUv.y * sg * cos(vShape.z), 0.0, 1.0);
      }
    }
    fragColor = vec4(vCol.rgb, vCol.a * floor(v * 255.0 + 0.5) / 255.0);
  } else {
    // (0.99.11: a picture in a mask's rounded corners -- vShape the mask's middle and half sizes,
    // the mode's bytes a squircle's and its radius in sixteenths: as the CPU's mask's cut)
    vec4 t = texture(sampler2D(uBitmap, uBitmapS), vUv).bgra;
    highp float rad = (vMode.z * 256.0 + vMode.w) / 16.0;
    highp float v = roundCover(vPos - vShape.xy, vShape.zw, rad, vMode.y > 0.5);
    fragColor = vec4(t.rgb * (1.0 - vCol.rgb), t.a * vCol.a * floor(v * 255.0 + 0.5) / 255.0);
  }
}
