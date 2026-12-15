#include "lib/bgfx_uniforms.glsl"

///////////////////////////////////////////////////////////
// VERTEX SHADER
///////////////////////////////////////////////////////////
#if SHADER_STAGE__VERTEX
#if FALLBACK_PASS
void main() {
    gl_Position = vec4(0.0);
}
#else
in vec3 a_position;
in vec2 a_texcoord0;

#if DO_INDIRECT_SPECULAR_UPSCALE_PASS
layout(location = 0) out vec2 v_texcoord0;
#endif

void main() {
#if DO_INDIRECT_SPECULAR_UPSCALE_PASS
    v_texcoord0 = a_texcoord0;
#endif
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
#endif //FALLBACK_PASS

// Indirect specular (reflections). Empty in the template.
#if DO_INDIRECT_SPECULAR_SHADING_PASS
out vec4 fragColor;

void main() {
    fragColor = vec4(0.0, 0.0, 0.0, 1.0);
}
#endif //DO_INDIRECT_SPECULAR_SHADING_PASS

#if DO_INDIRECT_SPECULAR_UPSCALE_PASS
SAMPLER2D(s_SpecularLighting);
SAMPLER2D(s_SceneDepth);

layout(location = 0) in vec2 v_texcoord0;
out vec4 fragColor;

void main() {
    fragColor = vec4(0.0);
    if (texture(s_SceneDepth, v_texcoord0).r < 1.0)
        fragColor.rgb = texture(s_SpecularLighting, v_texcoord0).rgb;
}
#endif //DO_INDIRECT_SPECULAR_UPSCALE_PASS
#endif //SHADER_STAGE__FRAGMENT
