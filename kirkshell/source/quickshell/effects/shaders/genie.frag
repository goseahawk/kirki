// The window's picture for genie.vert: its rounded corners, fading away as it
// reaches the icon.
#version 440

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float progress;
    float radius;
    vec4 from;
    vec4 to;
};

layout(binding = 1) uniform sampler2D source;

void main() {
    // round the corners, as Hyprland does
    vec2 size = from.zw;
    vec2 p = qt_TexCoord0 * size;
    vec2 q = min(p, size - p);
    float a = 1.0;
    if (q.x < radius && q.y < radius)
        a = clamp(radius - length(vec2(radius) - q) + 0.5, 0.0, 1.0);

    float fade = 1.0 - smoothstep(0.82, 1.0, progress);
    fragColor = texture(source, qt_TexCoord0) * (qt_Opacity * a * fade);
}
