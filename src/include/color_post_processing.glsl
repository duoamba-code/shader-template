///////////////////////////////////////////////////////////
// VERTEX SHADER
///////////////////////////////////////////////////////////
#if SHADER_STAGE__VERTEX
in vec3 a_position;
in vec2 a_texcoord0;

SAMPLER2D(s_ColorTexture);
SAMPLER2D(s_PreExposureLuminance);

layout(location = 0) out vec2 v_texcoord0;
layout(location = 1) out float v_meter;   // fix 236: luminansi log-rata-rata bagian tengah layar

// dihitung di vertex shader: 49 sampel x beberapa vertex, hampir tanpa biaya
float centerMeter() {
    float pre = textureLod(s_PreExposureLuminance, vec2(0.5), 0.0).r;
    if (!(pre > 0.0)) return 0.0;
    float sum = 0.0;
    float wsum = 0.0;
    for (int y = -3; y <= 3; y++) {
        for (int x = -3; x <= 3; x++) {
            vec2 g = vec2(float(x), float(y));
            vec3 c = textureLod(s_ColorTexture, vec2(0.5) + g * 0.1, 0.0).rgb;
            float l = dot(c, vec3(0.2126, 0.7152, 0.0722)) * max(pre, 1e-4) / 0.18;
            if (!(l >= 0.0)) continue;
            float w = exp(-dot(g, g) / 8.0);
            sum += w * log(clamp(l, 0.02, 12.0));
            wsum += w;
        }
    }
    return wsum > 0.0 ? exp(sum / wsum) : 0.0;
}

void main() {
    v_texcoord0 = a_texcoord0;
    v_meter = centerMeter();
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
SAMPLER2D(s_AverageLuminance);   // rata-rata luminansi teradaptasi (LuminanceHistogram vanilla)

#include "lib/common.glsl"

uniform vec4 SunColor;   // r = 1 cerah, kecil saat hujan (sama dengan pass cahaya). Kalau engine tidak mengisinya di pass ini nilainya 0 atau 1: tidak ada efek

// Sama dengan tone() di Atmosfer_LUT.html: eksposur tetap, ACES (Narkowicz), gamma 2.2
#include "lib/exposure.glsl"

#define AE_METER 0             // 1 = batang debug luminansi

// 0 = cerah .. 1 = hujan penuh. SunColor.r <= 0.001 = uniform tidak terisi: dianggap cerah
float rainMood() {
    float r = 1.0 - clamp(SunColor.r, 0.0, 1.0);
    return SunColor.r > 0.001 ? rainAmount(r) : 0.0;
}

vec3 toneHtml(vec3 c, float exposure) {
    c *= exposure;
    c = clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), 0.0, 1.0);
    return pow(c, vec3(1.0 / 2.2));
}

layout(location = 0) in vec2 v_texcoord0;
layout(location = 1) in float v_meter;
out vec4 fragColor;

void main() {
    vec3 color = texture(s_ColorTexture, v_texcoord0).rgb;
    float avgLum = texture(s_PreExposureLuminance, vec2(0.5)).r;
    color = san(unExposeLighting(san(color), san(avgLum)));   // back to scene-referred light
#if AE_ENABLED
    float sceneAvg = texture(s_AverageLuminance, vec2(0.5)).r;
    if (sceneAvg > 0.0 && v_meter > 0.0) sceneAvg = exp(mix(log(sceneAvg), log(v_meter), AE_CENTER_WEIGHT));
    color = toneHtml(max(color, vec3(0.0)), autoExposure(sceneAvg) * mix(1.0, AE_RAIN_BIAS, rainMood()));
#else
    color = toneHtml(max(color, vec3(0.0)), 0.6 * HTML_EXPOSURE * mix(1.0, AE_RAIN_BIAS, rainMood()));
#endif

    // fix 163: hujan = gambar memudar dan dingin (awan tebal, tanpa matahari)
    float rm = rainMood();
    color = mix(color, vec3(dot(color, LUMA_REC709)), RAIN_POST_DESAT * rm) * mix(vec3(1.0), RAIN_POST_TINT, rm);

    vec4 overlay = texture(s_RasterizedColor, v_texcoord0);
    color = mix(color, overlay.rgb, overlay.a);

#if AE_ENABLED && AE_METER
    // panjang batang: log2 luminansi dari -8 (kiri) sampai +4 (ujung), garis putih = 1.0
    vec2 m = vec2(v_texcoord0.x, v_texcoord0.y);
    if (m.x < 0.3 && m.y < 0.015) {
        float v = m.x / 0.3;
        float len = sceneAvg > 0.0 ? clamp((log2(sceneAvg) + 8.0) / 12.0, 0.01, 1.0) : 1.0;
        color = v < len ? (sceneAvg > 0.0 ? vec3(0.0, 1.0, 0.0) : vec3(1.0, 0.0, 0.0)) : vec3(0.0);
        if (abs(v - 8.0 / 12.0) < 0.004) color = vec3(1.0);
    }
#endif

    fragColor = vec4(clamp(color, 0.0, 1.0), 1.0);
}
#endif //SHADER_STAGE__FRAGMENT
