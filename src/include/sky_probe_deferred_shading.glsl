///////////////////////////////////////////////////////////
// VERTEX SHADER
///////////////////////////////////////////////////////////
#if SHADER_STAGE__VERTEX
#if FALLBACK_PASS
void main() {
    gl_Position = vec4(0.0);
}
#else
uniform vec4 SunDir;
uniform vec4 MoonDir;
uniform vec4 SunColor;

#include "lib/lighting.glsl"

in vec3 a_position;
in vec2 a_texcoord0;

layout(location = 3) flat out vec3 v_scatterColor;
layout(location = 1) out vec2 v_texcoord0;

void main() {
    v_texcoord0 = a_texcoord0;
    vec3 absorbColor, scatterColor;
    calcBaseLighting(SunDir.xyz, MoonDir.xyz, SunColor.r, absorbColor, scatterColor);
    v_scatterColor = scatterColor;
    gl_Position = vec4(a_position.xy * 2.0 - 1.0, a_position.z, 1.0);
}
#endif
#endif //SHADER_STAGE__VERTEX

///////////////////////////////////////////////////////////
// FRAGMENT SHADER
///////////////////////////////////////////////////////////
#if SHADER_STAGE__FRAGMENT
#if FALLBACK_PASS
out vec4 fragColor;
void main() {
    fragColor = vec4(0.0);
}
#else
// Sky probe (cubemap used for reflections). Flat color in the template.
layout(location = 3) flat in vec3 v_scatterColor;
layout(location = 1) in vec2 v_texcoord0;

out vec4 fragColor;

void main() {
    fragColor = vec4(v_scatterColor, 1.0);
}
#endif
#endif //SHADER_STAGE__FRAGMENT
