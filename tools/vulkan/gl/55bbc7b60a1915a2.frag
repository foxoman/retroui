#version 300 es
precision mediump float;
precision highp int;

uniform highp float uW[64];

uniform highp vec2 uSize;
uniform highp vec2 uDir;
uniform highp float uR;
uniform highp float uPass;

uniform highp sampler2D uTex;

layout(location = 0) out highp vec4 fragColor;

highp vec4 pre(highp vec4 c)
{
    highp vec4 _25;
    if (uPass < 0.5)
    {
        _25 = vec4(c.xyz * c.w, c.w);
    }
    else
    {
        _25 = c;
    }
    return _25;
}

void main()
{
    highp vec2 uv = gl_FragCoord.xy / uSize;
    highp vec4 param = texture(uTex, uv);
    highp vec4 acc = pre(param) * uW[0];
    for (int i = 1; i < 64; i++)
    {
        if (float(i) > uR)
        {
            break;
        }
        highp vec2 o = (uDir * float(i)) / uSize;
        highp vec4 param_1 = texture(uTex, uv + o);
        highp vec4 param_2 = texture(uTex, uv - o);
        acc += ((pre(param_1) + pre(param_2)) * uW[i]);
    }
    if (uPass > 0.5)
    {
        if (acc.w > 0.00200000009499490261077880859375)
        {
            highp vec4 _150 = acc;
            highp float _153 = acc.w;
            highp vec3 _155 = _150.xyz / vec3(_153);
            acc.x = _155.x;
            acc.y = _155.y;
            acc.z = _155.z;
        }
        else
        {
            acc = vec4(0.0);
        }
    }
    fragColor = clamp(acc, vec4(0.0), vec4(1.0));
}
