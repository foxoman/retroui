// Stripes that stand still (0.99.34): an effect with no `uTime`, drawn once while its numbers stay
// -- the tests' own, made by `python3 tools/shaders.py --effect examples/effects/stripes.frag`.
//
// Developed by Sultan Al Isaiee @foxoman -- www.foxoman.net
layout(push_constant) uniform P {
  vec2 uSize;     // (the kit's: the effect's size, device pixels)
  float uWidth;   // a stripe's width, pixels
  vec4 uTop;      // the stripes' colour in the top half
  vec4 uFoot;     // ... in the bottom half
} p;

vec4 effect(vec2 uv, vec2 px) {
  return mod(floor(px.x / p.uWidth), 2.0) < 1.0 ? (uv.y < 0.5 ? p.uTop : p.uFoot) : picture(uv);
}
