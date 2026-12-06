#version 300 es
precision mediump float;
precision highp int;

uniform highp sampler2D uMask;
uniform highp sampler2D uColor;
uniform highp sampler2D uBitmap;

in vec4 vMode;
layout(location = 0) out vec4 fragColor;
in vec4 vCol;
in highp vec2 vUv;
in highp vec2 vPos;

void main()
{
    float m = vMode.x;
    if (m < 0.5)
    {
        fragColor = vCol;
    }
    else
    {
        if (m < 1.5)
        {
            fragColor = vec4(vCol.xyz, vCol.w * texture(uMask, vUv).w);
        }
        else
        {
            if (m < 2.5)
            {
                vec4 t = texture(uColor, vUv).zyxw;
                fragColor = vec4(t.xyz, t.w * vCol.w);
            }
            else
            {
                if (m < 3.5)
                {
                    vec4 t_1 = texture(uBitmap, vUv).zyxw;
                    fragColor = vec4(t_1.xyz * (vec3(1.0) - vCol.xyz), t_1.w * vCol.w);
                }
                else
                {
                    if (m < 4.5)
                    {
                        vec2 q = floor(vPos / vec2(vMode.y));
                        if (mod(q.x + q.y, 2.0) > 0.5)
                        {
                            discard;
                        }
                        fragColor = vCol;
                    }
                    else
                    {
                        if (m < 5.5)
                        {
                            float t_2 = mod((floor(vUv.x) + floor(vUv.y)) + vMode.y, 8.0);
                            bvec4 _173 = bvec4(t_2 < 4.0);
                            fragColor = vec4(_173.x ? vec4(0.0, 0.0, 0.0, 1.0).x : vec4(1.0).x, _173.y ? vec4(0.0, 0.0, 0.0, 1.0).y : vec4(1.0).y, _173.z ? vec4(0.0, 0.0, 0.0, 1.0).z : vec4(1.0).z, _173.w ? vec4(0.0, 0.0, 0.0, 1.0).w : vec4(1.0).w);
                        }
                        else
                        {
                            if (mod(floor(vUv.x) + floor(vUv.y), 2.0) > 0.5)
                            {
                                discard;
                            }
                            fragColor = vCol;
                        }
                    }
                }
            }
        }
    }
}
