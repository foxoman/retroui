#version 300 es
precision mediump float;
precision highp int;

uniform highp vec4 uSrc;
uniform highp vec4 uTint;
uniform highp vec4 uRect;
uniform highp vec2 uSmall;
uniform highp vec2 uRad;
uniform highp float uKit;
uniform highp float uPass;

uniform highp sampler2D uTex;

layout(location = 0) out highp vec4 fragColor;

highp vec2 at(highp float k, highp float n)
{
    highp float u = floor(((((2.0 * k) + 1.0) * 128.0) + 0.5) / uSrc.z) - 128.0;
    if (u <= 0.0)
    {
        return vec2(0.0);
    }
    highp float i0 = floor(u / 256.0);
    return vec2(min(i0, n - 1.0), u - (i0 * 256.0));
}

highp vec4 px(highp float i, highp float j)
{
    if (uKit > 0.5)
    {
        return floor((texture(uTex, vec2((i + 0.5) / uSmall.x, (j + 0.5) / uSmall.y)).zyxw * 255.0) + vec4(0.5));
    }
    return floor((texture(uTex, vec2((i + 0.5) / uSmall.x, ((uSmall.y - j) - 0.5) / uSmall.y)) * 255.0) + vec4(0.5));
}

highp vec4 mixp(highp vec4 a, highp vec4 b, highp float t)
{
    return floor(((a * (256.0 - t)) + (b * t)) / vec4(256.0));
}

highp float cover(highp vec2 q)
{
    highp float r = uRad.x;
    if (r < 0.5)
    {
        return 256.0;
    }
    highp float l = uRect.x + r;
    highp float rr = (uRect.x + uRect.z) - r;
    highp float t = uRect.y + r;
    highp float b = (uRect.y + uRect.w) - r;
    bool _194 = q.x >= l;
    bool _201;
    if (_194)
    {
        _201 = q.x <= rr;
    }
    else
    {
        _201 = _194;
    }
    if (_201)
    {
        return 256.0;
    }
    bool _208 = q.y >= t;
    bool _215;
    if (_208)
    {
        _215 = q.y <= b;
    }
    else
    {
        _215 = _208;
    }
    if (_215)
    {
        return 256.0;
    }
    highp vec2 d = q - vec2((q.x < l) ? l : rr, (q.y < t) ? t : b);
    highp float e;
    if (uRad.y > 0.5)
    {
        highp vec2 a = abs(d) / vec2(max(r, 0.001000000047497451305389404296875));
        e = r * sqrt(sqrt((((a.x * a.x) * a.x) * a.x) + (((a.y * a.y) * a.y) * a.y)));
    }
    else
    {
        e = length(d);
    }
    return clamp(floor(((r - e) + 0.5) * 256.0), 0.0, 256.0);
}

void main()
{
    highp float x = floor(gl_FragCoord.x);
    highp float y = (uSrc.w - 1.0) - floor(gl_FragCoord.y);
    highp float param = x - uSrc.x;
    highp float param_1 = uSmall.x;
    highp vec2 ax = at(param, param_1);
    highp float param_2 = y - uSrc.y;
    highp float param_3 = uSmall.y;
    highp vec2 ay = at(param_2, param_3);
    highp float i1 = min(ax.x + 1.0, uSmall.x - 1.0);
    highp float j1 = min(ay.x + 1.0, uSmall.y - 1.0);
    highp float param_4 = ax.x;
    highp float param_5 = ay.x;
    highp float param_6 = i1;
    highp float param_7 = ay.x;
    highp vec4 param_8 = px(param_4, param_5);
    highp vec4 param_9 = px(param_6, param_7);
    highp float param_10 = ax.y;
    highp float param_11 = ax.x;
    highp float param_12 = j1;
    highp float param_13 = i1;
    highp float param_14 = j1;
    highp vec4 param_15 = px(param_11, param_12);
    highp vec4 param_16 = px(param_13, param_14);
    highp float param_17 = ax.y;
    highp vec4 param_18 = mixp(param_8, param_9, param_10);
    highp vec4 param_19 = mixp(param_15, param_16, param_17);
    highp float param_20 = ay.y;
    highp vec4 c = mixp(param_18, param_19, param_20);
    if (uTint.w > 0.0)
    {
        highp vec4 v = ((vec4(uTint.xyz, 255.0) * uTint.w) + (c * (255.0 - uTint.w))) + vec4(128.0);
        c = floor((v + floor(v / vec4(256.0))) / vec4(256.0));
    }
    highp vec2 param_21 = vec2(x + 0.5, y + 0.5);
    highp float cov = cover(param_21) / 256.0;
    if (uPass > 1.5)
    {
        fragColor = (c / vec4(255.0)) * cov;
    }
    else
    {
        if (uPass > 0.5)
        {
            fragColor = vec4(cov);
        }
        else
        {
            fragColor = vec4(c.xyz / vec3(255.0), cov);
        }
    }
}
