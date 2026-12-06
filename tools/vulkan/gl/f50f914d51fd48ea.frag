#version 300 es
precision mediump float;
precision highp int;

uniform highp vec4 uPart;
uniform highp vec4 uRect;
uniform highp vec2 uRadH;
uniform highp float uPass;

uniform highp sampler2D uTex;

layout(location = 0) out highp vec4 fragColor;

void main()
{
    highp vec2 f = floor(gl_FragCoord.xy);
    highp vec4 t = texture(uTex, ((f - uPart.xy) + vec2(0.5)) / uPart.zw);
    highp float fx = f.x + 0.5;
    highp float fy = ((uRadH.y - 1.0) - f.y) + 0.5;
    highp float r = uRadH.x;
    highp float l = uRect.x + r;
    highp float rr = (uRect.x + uRect.z) - r;
    highp float tt = uRect.y + r;
    highp float b = (uRect.y + uRect.w) - r;
    highp float cov = 256.0;
    bool _107 = (fx < l) || (fx > rr);
    bool _117;
    if (_107)
    {
        _117 = (fy < tt) || (fy > b);
    }
    else
    {
        _117 = _107;
    }
    if (_117)
    {
        highp float cx = (fx < l) ? l : rr;
        highp float cy = (fy < tt) ? tt : b;
        highp float d = sqrt(((fx - cx) * (fx - cx)) + ((fy - cy) * (fy - cy)));
        cov = clamp(floor(((r - d) + 0.5) * 256.0), 0.0, 256.0);
    }
    highp float w = (255.0 - min(255.0, floor((cov * 255.0) / 256.0))) / 255.0;
    if (uPass > 1.5)
    {
        fragColor = t * w;
    }
    else
    {
        if (uPass > 0.5)
        {
            fragColor = vec4(w);
        }
        else
        {
            fragColor = vec4(t.xyz, w);
        }
    }
}
