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

// Sama dengan tone() di Atmosfer_LUT.html: eksposur tetap, ACES (Narkowicz), gamma 2.2
#define TONE_SATURATION 1.18  // 1 = warna lama
#define TONE_CONTRAST 1.07    // 1 = kontras lama
#define HTML_EXPOSURE 0.9     // ex di HTML (siang = 1). Naikkan kalau gua / interior terlalu gelap

vec3 toneHtml(vec3 c) {
    c *= 0.6 * HTML_EXPOSURE;
    c = clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), 0.0, 1.0);
    c = pow(c, vec3(1.0 / 2.2));
    c = clamp(saturation(c, TONE_SATURATION), 0.0, 1.0);
    return clamp((c - 0.5) * TONE_CONTRAST + 0.5, 0.0, 1.0);
}

in vec2 v_texcoord0;
out vec4 fragColor;

void main() {
    vec3 color = texture(s_ColorTexture, v_texcoord0).rgb;
    float avgLum = texture(s_PreExposureLuminance, vec2(0.5)).r;
    color = unExposeLighting(color, avgLum);   // back to scene-referred light
    color = toneHtml(max(color, vec3(0.0)));

    vec4 overlay = texture(s_RasterizedColor, v_texcoord0);
    color = mix(color, overlay.rgb, overlay.a);

    fragColor = vec4(clamp(color, 0.0, 1.0), 1.0);
}
#endif //SHADER_STAGE__FRAGMENT
