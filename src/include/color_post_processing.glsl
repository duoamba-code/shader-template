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

// Uncharted 2 filmic curve (Hable). Soft toe (shadows keep depth instead of looking lifted),
// long gentle shoulder (highlights roll off warm instead of clipping), per channel so bright
// colours desaturate naturally.
vec3 hableCurve(vec3 x) {
    const float A = 0.15;
    const float B = 0.50;
    const float C = 0.10;
    const float D = 0.20;
    const float E = 0.02;
    const float F = 0.30;
    return ((x * (A * x + C * B) + D * E) / (x * (A * x + B) + D * F)) - E / F;
}

vec3 tonemapNatural(vec3 color) {
    const vec3 whitePoint = vec3(11.2);
    vec3 mapped = hableCurve(color * TONEMAP_EXPOSURE_BIAS) / hableCurve(whitePoint);
    return saturation(mapped, TONEMAP_SATURATION);
}

in vec2 v_texcoord0;
out vec4 fragColor;

void main() {
    vec3 color = texture(s_ColorTexture, v_texcoord0).rgb;
    float avgLum = texture(s_PreExposureLuminance, vec2(0.5)).r;
    color = unExposeLighting(color, avgLum);   // back to scene-referred light

#if AUTO_EXPOSURE
    // Eye adaptation: avgLum is the engine's (temporally smoothed) average scene luminance.
    float ev = clamp(EXPOSURE_TARGET / max(avgLum, EPS_4), EXPOSURE_MIN, EXPOSURE_MAX);
    color *= pow(ev, EXPOSURE_ADAPT);
#endif

    color *= WARM_WHITE_BALANCE;
    color = tonemapNatural(max(color, vec3(0.0)));
    color = fromLinear(color);

    vec4 overlay = texture(s_RasterizedColor, v_texcoord0);
    color = mix(color, overlay.rgb, overlay.a);

    fragColor = vec4(clamp(color, 0.0, 1.0), 1.0);
}
#endif //SHADER_STAGE__FRAGMENT
