#version 450
// (0.99.12, Vulkan on Android only) The picture's YUV turned to RGB by its sampler (a conversion of
// the decoder's format's, immutable in the set), kept as the kit's pictures are: blue, green, red.
layout(set = 0, binding = 0) uniform sampler2D uVideo;
layout(location = 0) in vec2 vUv;
layout(location = 0) out vec4 fragColor;
void main() { fragColor = vec4(texture(uVideo, vUv).bgr, 1.0); }
