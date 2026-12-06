#version 450
// Frosted glass (0.99.2): the frame under it made f times smaller, each small pixel the average of
// its square -- whole levels summed and divided as the CPU's integers are, so both draw the same.
layout(set = 0, binding = 0) uniform texture2D uTex;
layout(set = 0, binding = 4) uniform sampler uTexS;
layout(push_constant) uniform P { vec2 uSrc; float uF; float uSh; float uAl; } p;
layout(location = 0) out vec4 fragColor;
void main() {
  float i = floor(gl_FragCoord.x);
  float j = p.uSh - 1.0 - floor(gl_FragCoord.y);
  float x0 = i * p.uF;
  float x1 = min(p.uSrc.x, x0 + p.uF);
  float y0 = j * p.uF;
  float y1 = min(p.uSrc.y, y0 + p.uF);
  vec4 acc = vec4(0.0);
  for (int b = 0; b < 16; b++) {
    float y = y0 + float(b);
    if (y >= y1) break;
    float ty = (p.uSrc.y - y - 0.5) / p.uSrc.y;
    for (int a = 0; a < 16; a++) {
      float x = x0 + float(a);
      if (x >= x1) break;
      acc += floor(texture(sampler2D(uTex, uTexS), vec2((x + 0.5) / p.uSrc.x, ty)) * 255.0 + 0.5);
    }
  }
  float n = (x1 - x0) * (y1 - y0);
  float al = p.uAl > 0.5 ? floor((acc.a + floor(n / 2.0) + 0.5) / n) / 255.0 : 1.0;
  fragColor = vec4(floor((acc.rgb + 0.5) / n) / 255.0, al);
}
