#version 300 es
precision mediump float;
precision highp int;

uniform highp vec2 uSize;
uniform highp vec2 uMeshSize;
uniform highp vec2 uOrigin;
uniform highp float uStep;
uniform highp float uScale;
uniform highp float uMax;
uniform highp float uFull;

uniform highp sampler2D uMeshX;
uniform highp sampler2D uMeshY;
uniform highp sampler2D uTex;

layout(location = 0) out highp vec4 fragColor;

highp float part(highp vec4 t)
{
    highp vec3 b = floor((t.xyz * 255.0) + vec3(0.5));
    return ((((((b.x * 65536.0) + (b.y * 256.0)) + b.z) / 16777215.0) * 2.0) - 1.0) * uMax;
}

highp vec2 moveAt(highp vec2 g)
{
    highp vec2 uv = (g + vec2(0.5)) / uMeshSize;
    highp vec4 param = texture(uMeshX, uv);
    highp vec4 param_1 = texture(uMeshY, uv);
    return vec2(part(param), part(param_1));
}

highp vec4 pix(highp vec2 q)
{
    bool _107 = uFull < 0.5;
    bool _140;
    if (_107)
    {
        bool _113 = q.x < 0.0;
        bool _120;
        if (!_113)
        {
            _120 = q.y < 0.0;
        }
        else
        {
            _120 = _113;
        }
        bool _130;
        if (!_120)
        {
            _130 = q.x >= uSize.x;
        }
        else
        {
            _130 = _120;
        }
        bool _139;
        if (!_130)
        {
            _139 = q.y >= uSize.y;
        }
        else
        {
            _139 = _130;
        }
        _140 = _139;
    }
    else
    {
        _140 = _107;
    }
    if (_140)
    {
        return vec4(0.0);
    }
    return texture(uTex, (clamp(q, vec2(0.0), uSize - vec2(1.0)) + vec2(0.5)) / uSize);
}

void main()
{
    highp vec2 f = uOrigin + (gl_FragCoord.xy * uScale);
    highp vec2 g = clamp(f / vec2(uStep), vec2(0.0), uMeshSize - vec2(1.0));
    highp vec2 g0 = max(min(floor(g), uMeshSize - vec2(2.0)), vec2(0.0));
    highp vec2 g1 = min(g0 + vec2(1.0), uMeshSize - vec2(1.0));
    highp vec2 t = g - g0;
    highp vec2 param = g0;
    highp vec2 param_1 = vec2(g1.x, g0.y);
    highp vec2 param_2 = vec2(g0.x, g1.y);
    highp vec2 param_3 = g1;
    highp vec2 o = mix(mix(moveAt(param), moveAt(param_1), vec2(t.x)), mix(moveAt(param_2), moveAt(param_3), vec2(t.x)), vec2(t.y));
    highp vec2 s = (((f + o) - uOrigin) / vec2(uScale)) - vec2(0.5);
    bool _260 = uFull < 0.5;
    bool _292;
    if (_260)
    {
        bool _266 = s.x < (-1.0);
        bool _273;
        if (!_266)
        {
            _273 = s.y < (-1.0);
        }
        else
        {
            _273 = _266;
        }
        bool _282;
        if (!_273)
        {
            _282 = s.x > uSize.x;
        }
        else
        {
            _282 = _273;
        }
        bool _291;
        if (!_282)
        {
            _291 = s.y > uSize.y;
        }
        else
        {
            _291 = _282;
        }
        _292 = _291;
    }
    else
    {
        _292 = _260;
    }
    if (_292)
    {
        fragColor = vec4(0.0);
        return;
    }
    highp vec2 q = floor(s);
    highp vec2 k = s - q;
    highp vec2 param_4 = q;
    highp vec4 a = pix(param_4);
    highp vec2 param_5 = q + vec2(1.0, 0.0);
    highp vec4 b = pix(param_5);
    highp vec2 param_6 = q + vec2(0.0, 1.0);
    highp vec4 c = pix(param_6);
    highp vec2 param_7 = q + vec2(1.0);
    highp vec4 d = pix(param_7);
    highp float wa = (1.0 - k.x) * (1.0 - k.y);
    highp float wb = k.x * (1.0 - k.y);
    highp float wc = (1.0 - k.x) * k.y;
    highp float wd = k.x * k.y;
    highp float al = (((a.w * wa) + (b.w * wb)) + (c.w * wc)) + (d.w * wd);
    highp vec3 rgb = (((a.xyz * (a.w * wa)) + (b.xyz * (b.w * wb))) + (c.xyz * (c.w * wc))) + (d.xyz * (d.w * wd));
    if ((al * 255.0) <= 0.00999999977648258209228515625)
    {
        fragColor = vec4(0.0);
    }
    else
    {
        fragColor = vec4(clamp(rgb / vec3(al), vec3(0.0), vec3(1.0)), clamp(al, 0.0, 1.0));
    }
}
