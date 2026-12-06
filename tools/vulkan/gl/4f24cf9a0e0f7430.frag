#version 300 es
precision mediump float;
precision highp int;

uniform highp vec2 uOff;
uniform highp vec2 uSize;

uniform highp sampler2D uTex;

layout(location = 0) out highp vec4 fragColor;

void main()
{
    fragColor = texture(uTex, ((floor(gl_FragCoord.xy) - uOff) + vec2(0.5)) / uSize);
}
