#version 450
// A dab through its tip, in its colour (premultiplied).
layout(set = 0, binding = 0) uniform texture2D uTip;
layout(set = 0, binding = 4) uniform sampler uTipS;
layout(push_constant) uniform P { vec2 uSize; vec4 uCol; } p;
layout(location = 0) in vec2 vUv;
layout(location = 1) in float vOp;
layout(location = 0) out vec4 fragColor;
void main() {
  float a = texture(sampler2D(uTip, uTipS), vUv).r * vOp;
  fragColor = vec4(p.uCol.r * a, p.uCol.g * a, p.uCol.b * a, a);
}
