#version 300 es
precision highp float;
#define varying in
#define texture2D texture
out highp vec4 retroFragColor;
#define gl_FragColor retroFragColor
uniform sampler2D uTex;
uniform vec4 uPart;
uniform vec4 uRect;
uniform vec2 uRadH;
uniform float uPass;
void main() {
  vec2 f = floor(gl_FragCoord.xy);
  vec4 t = texture2D(uTex, (f - uPart.xy + 0.5) / uPart.zw);
  float fx = f.x + 0.5;
  float fy = uRadH.y - 1.0 - f.y + 0.5;
  float r = uRadH.x;
  float l = uRect.x + r;
  float rr = uRect.x + uRect.z - r;
  float tt = uRect.y + r;
  float b = uRect.y + uRect.w - r;
  float cov = 256.0;
  if ((fx < l || fx > rr) && (fy < tt || fy > b)) {
    float cx = fx < l ? l : rr;
    float cy = fy < tt ? tt : b;
    float d = sqrt((fx - cx) * (fx - cx) + (fy - cy) * (fy - cy));
    cov = clamp(floor((r - d + 0.5) * 256.0), 0.0, 256.0);
  }
  float w = (255.0 - min(255.0, floor(cov * 255.0 / 256.0))) / 255.0;
  if (uPass > 1.5) gl_FragColor = t * w;
  else if (uPass > 0.5) gl_FragColor = vec4(w);
  else gl_FragColor = vec4(t.rgb, w);
}
