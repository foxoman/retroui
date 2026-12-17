// Rings running out from the middle, over the picture given (0.99.34): an app's own effect, made
// into every backend's language by `python3 tools/shaders.py --effect examples/effects/ripple.frag`.
//
// Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net -- sultan@foxoman.net
layout(push_constant) uniform P {
  vec2 uSize;     // (the kit's: the effect's size, device pixels)
  float uTime;    // (the kit's: seconds -- the effect moves)
  float uSpeed;   // how fast the rings run
  vec4 uTint;     // their colour, straight alpha
} p;

vec4 effect(vec2 uv, vec2 px) {
  vec2 d = uv - 0.5;
  d.x *= p.uSize.x / p.uSize.y;
  float r = length(d);
  float ring = 0.5 + 0.5 * sin(r * 40.0 - p.uTime * p.uSpeed);
  vec4 under = picture(uv + normalize(d + 1e-5) * ring * 0.01);
  float a = p.uTint.a * ring * (1.0 - smoothstep(0.3, 0.5, r));
  return vec4(mix(under.rgb, p.uTint.rgb, a), max(under.a, a));
}
