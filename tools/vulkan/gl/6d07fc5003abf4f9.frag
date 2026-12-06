#version 300 es
precision mediump float;
precision highp int;

uniform highp float uClear;
uniform highp float uFlip;

uniform highp sampler2D uFrame;

in highp vec2 vUv;
layout(location = 0) out highp vec4 fragColor;

void main()
{
    highp vec2 _33;
    if (uFlip > 0.5)
    {
        _33 = vec2(vUv.x, 1.0 - vUv.y);
    }
    else
    {
        _33 = vUv;
    }
    highp vec4 c = texture(uFrame, _33);
    highp float _63;
    if (uClear > 0.5)
    {
        _63 = c.w;
    }
    else
    {
        _63 = 1.0;
    }
    fragColor = vec4(c.xyz, _63);
}
