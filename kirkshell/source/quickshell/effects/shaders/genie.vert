// The minimize animation ("magic lamp"): the window bends towards its icon on
// the panel and flows into it. progress 0 is the window where it is, 1 the
// window squeezed into the icon. Positions are in the item's coordinates;
// the window's picture covers "from" and ends up covering "to".
//
// Built into genie.vert.qsb with Qt's qsb (see build.sh).
#version 440

layout(location = 0) in vec4 qt_Vertex;
layout(location = 1) in vec2 qt_MultiTexCoord0;
layout(location = 0) out vec2 qt_TexCoord0;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float progress;
    float radius;
    vec4 from; // x, y, width, height
    vec4 to;
};

out gl_PerVertex { vec4 gl_Position; };

void main() {
    vec2 uv = qt_MultiTexCoord0;
    qt_TexCoord0 = uv;

    // First the window's bottom bends towards the icon...
    float bend = smoothstep(0.0, 0.4, progress);
    // ...then it flows down into it, the bottom first, so it stretches.
    const float lag = 0.5;
    float slide = clamp((progress - 0.1) / 0.9, 0.0, 1.0);
    float s = clamp(slide * (1.0 + lag) - (1.0 - uv.y) * lag, 0.0, 1.0);
    s = s * s * (3.0 - 2.0 * s);
    float y = mix(from.y + uv.y * from.w, to.y + uv.y * to.w, s);

    // The funnel: as wide as the window at its top, as wide as the icon at
    // the icon, curving in between.
    float span = to.y - from.y;
    float k = span > 1.0 ? clamp((y - from.y) / span, 0.0, 1.0) : s;
    k = k * k * (3.0 - 2.0 * k);
    float left = mix(from.x, mix(from.x, to.x, k), bend);
    float right = mix(from.x + from.z, mix(from.x + from.z, to.x + to.z, k), bend);

    gl_Position = qt_Matrix * vec4(mix(left, right, uv.x), y, 0.0, 1.0);
}
