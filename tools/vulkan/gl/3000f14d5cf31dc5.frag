#version 300 es
precision mediump float;
precision highp int;

uniform highp vec2 uSize;
uniform highp vec2 uDir;
uniform highp float uHs;
uniform highp float uAl;

uniform highp sampler2D uTex;

layout(location = 0) out highp vec4 fragColor;

void main()
{
    highp vec2 q0 = floor(gl_FragCoord.xy);
    highp vec4 acc = vec4(0.0);
    for (int k = 0; k < 129; k++)
    {
        highp float o = float(k) - uHs;
        if (o > uHs)
        {
            break;
        }
        highp vec2 q = clamp(q0 + (uDir * o), vec2(0.0), uSize - vec2(1.0));
        acc += floor((texture(uTex, (q + vec2(0.5)) / uSize) * 255.0) + vec4(0.5));
    }
    highp float w = (2.0 * uHs) + 1.0;
    highp float _106;
    if (uAl > 0.5)
    {
        _106 = floor(((acc.w + uHs) + 0.5) / w) / 255.0;
    }
    else
    {
        _106 = 1.0;
    }
    highp float al = _106;
    fragColor = vec4(floor((acc.xyz + vec3(0.5)) / vec3(w)) / vec3(255.0), al);
}
