#version 300 es
uniform vec2 uSize;
uniform vec4 uCol;

out vec2 vUv;
layout(location = 1) in vec2 aUv;
out float vOp;
layout(location = 2) in float aOp;
layout(location = 0) in vec2 aPos;

void main()
{
    vUv = aUv;
    vOp = aOp;
    gl_Position = vec4(((aPos / uSize) * 2.0) - vec2(1.0), 0.0, 1.0);
}
