#version 300 es
precision mediump float;
precision highp int;

uniform highp vec2 uSize;
uniform highp float uN;

uniform highp sampler2D uTex;
uniform highp sampler2D uLut;

layout(location = 0) out highp vec4 fragColor;

highp vec3 at(highp float r, highp float g, highp float b)
{
    highp vec2 q = vec2((((g * uN) + b) + 0.5) / (uN * uN), (r + 0.5) / uN);
    return texture(uLut, q).zyx;
}

void main()
{
    highp vec4 c = texture(uTex, gl_FragCoord.xy / uSize);
    highp vec3 rgb = c.zyx * (uN - 1.0);
    highp vec3 i0 = floor(min(rgb, vec3(uN - 2.0)));
    highp vec3 f = rgb - i0;
    highp float param = i0.x;
    highp float param_1 = i0.y;
    highp float param_2 = i0.z;
    highp float param_3 = i0.x;
    highp float param_4 = i0.y;
    highp float param_5 = i0.z + 1.0;
    highp vec3 c00 = mix(at(param, param_1, param_2), at(param_3, param_4, param_5), vec3(f.z));
    highp float param_6 = i0.x;
    highp float param_7 = i0.y + 1.0;
    highp float param_8 = i0.z;
    highp float param_9 = i0.x;
    highp float param_10 = i0.y + 1.0;
    highp float param_11 = i0.z + 1.0;
    highp vec3 c01 = mix(at(param_6, param_7, param_8), at(param_9, param_10, param_11), vec3(f.z));
    highp float param_12 = i0.x + 1.0;
    highp float param_13 = i0.y;
    highp float param_14 = i0.z;
    highp float param_15 = i0.x + 1.0;
    highp float param_16 = i0.y;
    highp float param_17 = i0.z + 1.0;
    highp vec3 c10 = mix(at(param_12, param_13, param_14), at(param_15, param_16, param_17), vec3(f.z));
    highp float param_18 = i0.x + 1.0;
    highp float param_19 = i0.y + 1.0;
    highp float param_20 = i0.z;
    highp float param_21 = i0.x + 1.0;
    highp float param_22 = i0.y + 1.0;
    highp float param_23 = i0.z + 1.0;
    highp vec3 c11 = mix(at(param_18, param_19, param_20), at(param_21, param_22, param_23), vec3(f.z));
    highp vec3 o = mix(mix(c00, c01, vec3(f.y)), mix(c10, c11, vec3(f.y)), vec3(f.x));
    fragColor = vec4(o.z, o.y, o.x, c.w);
}
