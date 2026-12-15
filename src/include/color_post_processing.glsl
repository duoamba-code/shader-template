///////////////////////////////////////////////////////////
// VERTEX SHADER
///////////////////////////////////////////////////////////
#if SHADER_STAGE__VERTEX
in vec3 a_position;
in vec2 a_texcoord0;

out vec2 v_texcoord0;

void main() {
    v_texcoord0 = a_texcoord0;
    gl_Position = vec4(a_position.xy * 2.0 - 1.0, 0.0, 1.0);
}
#endif

///////////////////////////////////////////////////////////
// FRAGMENT SHADER
///////////////////////////////////////////////////////////
#if SHADER_STAGE__FRAGMENT
SAMPLER2D(s_ColorTexture);
SAMPLER2D(s_PreExposureLuminance);
SAMPLER2D(s_RasterizedColor);

#include "lib/common.glsl"

// Values below TONEMAP_KNEE are left untouched (no added contrast).
// Only highlights above it are rolled off smoothly towards 1.0.
#define TONEMAP_KNEE 0.7

vec3 softShoulder(vec3 x) {
    float range = 1.0 - TONEMAP_KNEE;
    vec3 over = max(x - TONEMAP_KNEE, vec3(0.0));
    vec3 rolled = TONEMAP_KNEE + range * (1.0 - exp(-over / range));
    return mix(x, rolled, step(vec3(TONEMAP_KNEE), x));
}

in vec2 v_texcoord0;
out vec4 fragColor;

void main() {
    vec3 color = texture(s_ColorTexture, v_texcoord0).rgb;
    color = unExposeLighting(color, texture(s_PreExposureLuminance, vec2(0.5)).r);

    color = softShoulder(max(color, vec3(0.0)));
    color = fromLinear(color);

    vec4 overlay = texture(s_RasterizedColor, v_texcoord0);
    color = mix(color, overlay.rgb, overlay.a);

    fragColor = vec4(clamp(color, 0.0, 1.0), 1.0);
}
#endif //SHADER_STAGE__FRAGMENT
