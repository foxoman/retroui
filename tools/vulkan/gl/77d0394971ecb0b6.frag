#version 300 es
precision mediump float;
precision highp int;

uniform highp vec4 uSrc;
uniform highp vec4 uLens;
uniform highp vec2 uSmall;
uniform highp vec2 uBand;

uniform highp sampler2D uTex;

layout(location = 0) out highp vec4 fragColor;

highp vec4 px(inout highp float i, inout highp float j)
{
    i = clamp(i, 0.0, uSmall.x - 1.0);
    j = clamp(j, 0.0, uSmall.y - 1.0);
    return floor((texture(uTex, vec2((i + 0.5) / uSmall.x, ((uSmall.y - j) - 0.5) / uSmall.y)) * 255.0) + vec4(0.5));
}

highp vec4 mixp(highp vec4 a, highp vec4 b, highp float t)
{
    return floor(((a * (256.0 - t)) + (b * t)) / vec4(256.0));
}

void main()
{
    highp float i = floor(gl_FragCoord.x);
    highp float j = (uSmall.y - 1.0) - floor(gl_FragCoord.y);
    highp float param = i;
    highp float param_1 = j;
    highp vec4 _110 = px(param, param_1);
    highp vec4 c = _110;
    highp float f = uSrc.z;
    highp float pxx = uSrc.x + ((i + 0.5) * f);
    highp float pyy = uSrc.y + ((j + 0.5) * f);
    highp float dx = pxx - uLens.x;
    highp float dy = pyy - uLens.y;
    highp float qx = abs(dx) - uLens.z;
    highp float qy = abs(dy) - uLens.w;
    highp float rr = uBand.x;
    highp float band = uBand.y;
    highp float nx = 0.0;
    highp float ny = 0.0;
    highp float d;
    if ((qx > 0.0) && (qy > 0.0))
    {
        highp float l = sqrt((qx * qx) + (qy * qy));
        d = l - rr;
        highp float _188;
        if (dx >= 0.0)
        {
            _188 = qx;
        }
        else
        {
            _188 = -qx;
        }
        nx = _188 / l;
        highp float _200;
        if (dy >= 0.0)
        {
            _200 = qy;
        }
        else
        {
            _200 = -qy;
        }
        ny = _200 / l;
    }
    else
    {
        if (qx > qy)
        {
            d = qx - rr;
            nx = (dx >= 0.0) ? 1.0 : (-1.0);
        }
        else
        {
            d = qy - rr;
            ny = (dy >= 0.0) ? 1.0 : (-1.0);
        }
    }
    bool _231 = d < 0.0;
    bool _238;
    if (_231)
    {
        _238 = d > (-band);
    }
    else
    {
        _238 = _231;
    }
    if (_238)
    {
        highp float t = 1.0 + (d / band);
        highp float amt = ((band * 0.89999997615814208984375) * t) * t;
        highp float u = (((pxx + (nx * amt)) - uSrc.x) / f) - 0.5;
        highp float v = (((pyy + (ny * amt)) - uSrc.y) / f) - 0.5;
        highp float i0 = floor(u);
        highp float j0 = floor(v);
        highp float tx = clamp(floor((u - i0) * 256.0), 0.0, 256.0);
        highp float ty = clamp(floor((v - j0) * 256.0), 0.0, 256.0);
        highp float param_2 = i0;
        highp float param_3 = j0;
        highp vec4 _302 = px(param_2, param_3);
        highp float param_4 = i0 + 1.0;
        highp float param_5 = j0;
        highp vec4 _308 = px(param_4, param_5);
        highp vec4 param_6 = _302;
        highp vec4 param_7 = _308;
        highp float param_8 = tx;
        highp float param_9 = i0;
        highp float param_10 = j0 + 1.0;
        highp vec4 _319 = px(param_9, param_10);
        highp float param_11 = i0 + 1.0;
        highp float param_12 = j0 + 1.0;
        highp vec4 _326 = px(param_11, param_12);
        highp vec4 param_13 = _319;
        highp vec4 param_14 = _326;
        highp float param_15 = tx;
        highp vec4 param_16 = mixp(param_6, param_7, param_8);
        highp vec4 param_17 = mixp(param_13, param_14, param_15);
        highp float param_18 = ty;
        c = mixp(param_16, param_17, param_18);
    }
    fragColor = c / vec4(255.0);
}
