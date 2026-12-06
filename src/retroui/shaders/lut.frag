#version 450
// Each pixel through a table of colours, read between them (Levels, Curves, Hue/Saturation...).
layout(set = 0, binding = 0) uniform texture2D uTex;
layout(set = 0, binding = 1) uniform texture2D uLut;
layout(set = 0, binding = 4) uniform sampler uTexS;
layout(set = 0, binding = 5) uniform sampler uLutS;
layout(push_constant) uniform P { vec2 uSize; float uN; } p;
layout(location = 0) out vec4 fragColor;
vec3 at(float r, float g, float b) {
  vec2 q = vec2((g * p.uN + b + 0.5) / (p.uN * p.uN), (r + 0.5) / p.uN);
  return texture(sampler2D(uLut, uLutS), q).bgr;
}
void main() {
  vec4 c = texture(sampler2D(uTex, uTexS), gl_FragCoord.xy / p.uSize);
  vec3 rgb = c.bgr * (p.uN - 1.0);
  vec3 i0 = floor(min(rgb, vec3(p.uN - 2.0)));
  vec3 f = rgb - i0;
  vec3 c00 = mix(at(i0.r, i0.g, i0.b), at(i0.r, i0.g, i0.b + 1.0), f.b);
  vec3 c01 = mix(at(i0.r, i0.g + 1.0, i0.b), at(i0.r, i0.g + 1.0, i0.b + 1.0), f.b);
  vec3 c10 = mix(at(i0.r + 1.0, i0.g, i0.b), at(i0.r + 1.0, i0.g, i0.b + 1.0), f.b);
  vec3 c11 = mix(at(i0.r + 1.0, i0.g + 1.0, i0.b), at(i0.r + 1.0, i0.g + 1.0, i0.b + 1.0), f.b);
  vec3 o = mix(mix(c00, c01, f.g), mix(c10, c11, f.g), f.r);
  fragColor = vec4(o.b, o.g, o.r, c.a);
}
