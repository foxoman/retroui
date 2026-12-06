#version 300 es
uniform vec2 uScale;

layout(location = 0) in vec2 aPos;
out vec2 vUv;
layout(location = 1) in vec2 aUv;
out vec2 vPos;
out vec4 vCol;
layout(location = 2) in vec4 aCol;
out vec4 vMode;
layout(location = 3) in vec4 aMode;

void main()
{
    gl_Position = vec4((aPos.x * uScale.x) - 1.0, 1.0 - (aPos.y * uScale.y), 0.0, 1.0);
    vUv = aUv;
    vPos = aPos;
    vCol = aCol;
    vMode = floor((aMode * 255.0) + vec4(0.5));
}
