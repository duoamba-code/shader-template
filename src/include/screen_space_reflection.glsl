#include "lib/bgfx_uniforms.glsl"

///////////////////////////////////////////////////////////
// VERTEX SHADER
///////////////////////////////////////////////////////////
#if SHADER_STAGE__VERTEX
in vec3 a_position;
in vec2 a_texcoord0;


void main() {
    gl_Position = vec4(a_position.xy * 2.0 - 1.0, 0.0, 1.0);
}
#endif

///////////////////////////////////////////////////////////
// FRAGMENT SHADER
///////////////////////////////////////////////////////////
#if SHADER_STAGE__FRAGMENT

out vec4 fragData0;

// Screen space reflections are disabled in the template: every pass outputs nothing.
void main() {
#if SSR_RAY_MARCH_PASS
    fragData0 = vec4(0.0, 0.0, 0.0, -1.0);
#else
    fragData0 = vec4(0.0);
#endif
}
#endif //SHADER_STAGE__FRAGMENT
