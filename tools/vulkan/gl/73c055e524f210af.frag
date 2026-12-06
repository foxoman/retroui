#version 300 es
precision mediump float;
precision highp int;

uniform highp vec2 uSize;
uniform highp vec4 uCol;

uniform highp sampler2D uTip;

in highp vec2 vUv;
in highp float vOp;
layout(location = 0) out highp vec4 fragColor;

void main()
{
    highp float a = texture(uTip, vUv).x * vOp;
    fragColor = vec4(uCol.x * a, uCol.y * a, uCol.z * a, a);
}
