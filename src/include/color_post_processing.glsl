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
SAMPLER2D(s_AverageLuminance);   // rata-rata luminansi teradaptasi (LuminanceHistogram vanilla)

#include "lib/common.glsl"

uniform vec4 SunColor;   // r = 1 cerah, kecil saat hujan (sama dengan pass cahaya). Kalau engine tidak mengisinya di pass ini nilainya 0 atau 1: tidak ada efek

// Sama dengan tone() di Atmosfer_LUT.html: eksposur tetap, ACES (Narkowicz), gamma 2.2
#define HTML_EXPOSURE 1.32     // ex di HTML (siang = 1). Naikkan kalau gua / interior terlalu gelap

// Auto exposure (fix 154): eksposur = AE_REF_EXP * (AE_REF_LUM / luminansi)^AE_STRENGTH, dikalibrasi ke siang terang
// AE_STRENGTH: 0 = eksposur tetap, 1 = semua adegan diratakan sama terang
#define AE_ENABLED 1
#define AE_LUM_MIN 0.02
#define AE_REF_LUM 2.5         // luminansi siang terang: tampilannya sama seperti fix 153
#define AE_REF_EXP 0.10
#define AE_STRENGTH 0.80
#define AE_EXP_MAX 1.5         // batas supaya gua / malam tidak jadi terang
#define AE_LUM_MAX 8.0
#define AE_METER 0             // 1 = batang debug luminansi

// 0 = cerah .. 1 = hujan penuh. SunColor.r <= 0.001 = uniform tidak terisi: dianggap cerah
float rainMood() {
    float r = 1.0 - clamp(SunColor.r, 0.0, 1.0);
    return SunColor.r > 0.001 ? rainAmount(r) : 0.0;
}

float autoExposure(float avg) {
    if (!(avg > 0.0)) return 0.6 * HTML_EXPOSURE * AE_BIAS;   // data kosong: eksposur tetap seperti sebelumnya
    float l = clamp(avg, AE_LUM_MIN, AE_LUM_MAX);
    return min(AE_REF_EXP * pow(AE_REF_LUM / l, AE_STRENGTH), AE_EXP_MAX) * AE_BIAS;
}

vec3 toneHtml(vec3 c, float exposure) {
    c *= exposure;
    c = clamp((c * (2.51 * c + 0.03)) / (c * (2.43 * c + 0.59) + 0.14), 0.0, 1.0);
    return pow(c, vec3(1.0 / 2.2));
}

in vec2 v_texcoord0;
out vec4 fragColor;

void main() {
    vec3 color = texture(s_ColorTexture, v_texcoord0).rgb;
    float avgLum = texture(s_PreExposureLuminance, vec2(0.5)).r;
    color = san(unExposeLighting(san(color), san(avgLum)));   // back to scene-referred light
#if AE_ENABLED
    float sceneAvg = texture(s_AverageLuminance, vec2(0.5)).r;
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
