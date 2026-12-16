#include "lib/bgfx_uniforms.glsl"

///////////////////////////////////////////////////////////
// VERTEX SHADER
///////////////////////////////////////////////////////////
#if SHADER_STAGE__VERTEX
#if FORWARD_PBR_TRANSPARENT_SKY_PROBE_PASS
void main() {
    gl_Position = vec4(0.0);
}
#else
#include "lib/gbuffer_utils.glsl"

in vec4 a_color0;
in vec3 a_position;
#if INSTANCING__ON
in vec4 i_data1;
in vec4 i_data2;
in vec4 i_data3;
#endif

layout(location = 0) out vec4 v_color0;

void main() {
#if INSTANCING__ON
    vec3 worldPos = (instanceMatrix(i_data1, i_data2, i_data3) * vec4(a_position, 1.0)).xyz;
#else
    vec3 worldPos = (u_model[0] * vec4(a_position, 1.0)).xyz;
#endif
    v_color0 = a_color0;
    gl_Position = u_viewProj * vec4(worldPos, 1.0);
}
#endif
#endif //SHADER_STAGE__VERTEX

///////////////////////////////////////////////////////////
// FRAGMENT SHADER
///////////////////////////////////////////////////////////
#if SHADER_STAGE__FRAGMENT
#if FORWARD_PBR_TRANSPARENT_SKY_PROBE_PASS
out vec4 fragColor;
void main() {
    fragColor = vec4(0.0);
}
#else
uniform vec4 StarsColor;

SAMPLER2D(s_PreviousFrameAverageLuminance);

#include "lib/common.glsl"

layout(location = 0) in vec4 v_color0;

out vec4 fragColor;

void main() {
    vec4 outColor = v_color0 * StarsColor;
    outColor.rgb = toLinear(outColor.rgb) * STARS_INTENSITY;

    outColor.rgb = preExposeLighting(outColor.rgb,
        texture(s_PreviousFrameAverageLuminance, vec2(0.5)).r);
    fragColor = outColor;
}
#endif
#endif //SHADER_STAGE__FRAGMENT
