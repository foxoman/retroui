#version 300 es
precision mediump float;
precision highp int;

uniform highp vec2 uSrc;
uniform highp float uF;
uniform highp float uSh;
uniform highp float uAl;

uniform highp sampler2D uTex;

layout(location = 0) out highp vec4 fragColor;

void main()
{
    highp float i = floor(gl_FragCoord.x);
    highp float j = (uSh - 1.0) - floor(gl_FragCoord.y);
    highp float x0 = i * uF;
    highp float x1 = min(uSrc.x, x0 + uF);
    highp float y0 = j * uF;
    highp float y1 = min(uSrc.y, y0 + uF);
    highp vec4 acc = vec4(0.0);
    for (int b = 0; b < 16; b++)
    {
        highp float y = y0 + float(b);
        if (y >= y1)
        {
            break;
        }
        highp float ty = ((uSrc.y - y) - 0.5) / uSrc.y;
        for (int a = 0; a < 16; a++)
        {
            highp float x = x0 + float(a);
            if (x >= x1)
            {
                break;
            }
            acc += floor((texture(uTex, vec2((x + 0.5) / uSrc.x, ty)) * 255.0) + vec4(0.5));
        }
    }
    highp float n = (x1 - x0) * (y1 - y0);
    highp float _160;
    if (uAl > 0.5)
    {
        _160 = floor(((acc.w + floor(n / 2.0)) + 0.5) / n) / 255.0;
    }
    else
    {
        _160 = 1.0;
    }
    highp float al = _160;
    fragColor = vec4(floor((acc.xyz + vec3(0.5)) / vec3(n)) / vec3(255.0), al);
}
