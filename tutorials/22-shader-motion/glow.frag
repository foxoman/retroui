// Lesson 22's effect: a soft light breathing in the middle, in the app's colour.
// Made into every backend's language by `python3 tools/shaders.py --effect glow.frag`.
layout(push_constant) uniform P {
  vec2 uSize;     // (the kit's: the effect's size, device pixels)
  float uTime;    // (the kit's: seconds -- the effect moves)
  float uSpeed;   // how fast it breathes
  vec4 uTint;     // its colour, straight alpha
} p;

vec4 effect(vec2 uv, vec2 px) {
  vec2 d = uv - 0.5;
  d.x *= p.uSize.x / p.uSize.y;
  float glow = 0.6 + 0.4 * sin(p.uTime * p.uSpeed);
  float a = p.uTint.a * glow * (1.0 - smoothstep(0.0, 0.5, length(d)));
  return vec4(p.uTint.rgb, a);
}
