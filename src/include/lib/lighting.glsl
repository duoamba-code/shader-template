#ifndef LIGHTING_INCLUDED
#define LIGHTING_INCLUDED

#include "common.glsl"
#include "sky_data.glsl"

// Direct light (sun / dusk sun / moon) and sky ambient, in LINEAR light, scene-referred.
//
// absorbColor  : colour/intensity of the direct light
// scatterColor : colour/intensity of the sky ambient light
//
// Balance: the sun is ~10x the sky ambient (SUN_INTENSITY vs ~0.3), so a lit face is clearly
// brighter than a face in shadow. The sun is warm (yellow-white), the ambient only mildly blue, so
// shadows do not turn cyan and grass does not turn blue-green. Brightness of the final picture is
// handled by the auto exposure in color_post_processing.glsl.
//
// Stability (night flicker): day / dusk / night are all derived from ONE signal, the signed sun
// elevation, and always add up to 1, so there is no frame where the light drops out while the
// engine switches between sun and moon. `norain` comes from SunColor.r, which is a colour and
// not a 0..1 weather factor, so it is clamped.
// Night: a clear, cool-white moonlight (direct light + shadow map) and a quiet, nearly neutral ambient.
// Before, the moon was ~0.1 and saturated blue: no readable shadows, everything one blue wash.
// Direct moon light ~0.4 against an ambient of ~0.06 gives shadows that read like the day ones.
#define SKY_AMBIENT_SCALE 0.53    // irradiance langit baked -> ambient scene
#define MOON_LIGHT_COLOR (0.076 * kelvinTint(MOON_KELVIN, 5778.0))
#define NIGHT_AMBIENT_COLOR vec3(0.0012)

// fix 159: hujan = langit tertutup awan tebal. Matahari tidak punya arah lagi (cahaya langsung nyaris hilang, jadi tidak menimpa pantulan
// genangan / metal), ambient lebih redup dan lebih abu-abu.

void calcBaseLighting(
    vec3 sunDir,
    vec3 moonDir,
    float norain,
    out vec3 absorbColor,
    out vec3 scatterColor
) {
    float wet = rainAmount(1.0 - clamp01(norain));   // 0 cerah .. 1 hujan penuh (sama dengan gWet)

    vec3 sd = normalize(sunDir);
    float h = sd.y;
    float night = nightFromSunHeight(h);

    // warna & absorpsi matahari = transmitansi atmosfer baked; ambient = irradiance langit baked
    vec3 sunC = skySunTrans(sd) * (SUN_INTENSITY * smoothstep(-0.02, 0.05, h))
        + MOON_LIGHT_COLOR * skySunTrans(-sd) * night;
    vec3 ambC = skyIrradiance(sd) * SKY_AMBIENT_SCALE + NIGHT_AMBIENT_COLOR * night;

    // fix 163: matahari dikurangi tebal awan hujan (Beer-Lambert, exp(-tau x hujan)): gerimis awal masih ada cahaya, hujan deras nyaris nol dan bayangan hilang.
    // Cahaya langit dikurangi gelapnya awan (RAIN_AMBIENT_MIN) dan dibuat abu-abu.
    sunC *= rainSunTrans(wet);
    float teduhL = smoothstep(0.55, 0.95, wet);   // fix 261: sama dengan teduh()
    sunC *= 1.0 - teduhL;
    ambC = mix(ambC, vec3(dot(ambC, vec3(0.2125, 0.7154, 0.0721))), RAIN_AMBIENT_DESAT * wet);
    ambC *= rainAmbientKeep(wet) * (1.0 - RAIN_TEDUH_AMBIENT * teduhL);

    absorbColor = sunC;
    scatterColor = ambC;
}

float diffuseLambert(vec3 n, vec3 l) {
    return clamp(dot(n, l), 0.0, 1.0);
}

// Kirin's "softSun": wrapped diffuse that keeps faces at a grazing angle to the light softly lit.
// FIX (double ambient): the wrap + 0.45 bias used to leave a constant floor (~7% at a face
// pointing fully away from the light), i.e. a hidden ambient term inside the direct light that
// was then added ON TOP of the real sky / block ambient. The value of a fully turned-away face is
// now subtracted and the curve renormalised, so the soft terminator stays but faces that look away
// from the light receive exactly 0 direct light and only get the ambient from ambient.glsl.
float diffuseSoft(vec3 n, vec3 l) {
    float wrap = clamp(l.y * 0.5, 0.0, 1.0);
    float x = clamp((mix(dot(n, l), 0.5, wrap) + 0.45) / 1.2, 0.0, 1.0);
    float xBack = clamp((mix(-1.0, 0.5, wrap) + 0.45) / 1.2, 0.0, 1.0);
    float soft = smoothstep(0.0, 1.0, x);
    float base = smoothstep(0.0, 1.0, xBack);
    return clamp((soft - base) / max(1.0 - base, EPS_4), 0.0, 1.0);
}

// fix 219: EON (energy-preserving Oren-Nayar, Portsmouth dkk. 2024). Hamburan tunggal Fujii + hamburan ganda antar
// tonjolan mikro, jadi blok kasar tidak kusam dan warna albedo makin pekat (bukan abu-abu). Hasil = PENGALI Lambert (per kanal).
#define EON_C1 (0.5 - 2.0 / (3.0 * 3.14159265))
#define EON_C2 (2.0 / 3.0 - 28.0 / (15.0 * 3.14159265))
float eonAlbedo(float mu, float r) {   // albedo arah (pendekatan polinomial)
    float m = 1.0 - mu;
    float gOverPi = m * (0.0571085289 + m * (0.491881867 + m * (-0.332181442 + m * 0.0714429953)));
    return (1.0 + r * gOverPi) / (1.0 + EON_C1 * r);
}
vec3 orenNayarFactor(vec3 n, vec3 l, vec3 v, float roughness, vec3 rho) {
    float r = clamp(roughness * ORENNAYAR_ROUGHNESS, 0.0, 1.0);
    float nl = clamp(dot(n, l), 0.0, 1.0);
    float nv = clamp(dot(n, v), 0.0, 1.0);   // normal map bisa membelakangi kamera
    float s = dot(l, v) - nl * nv;
    float sOverT = s > 0.0 ? s / max(max(nl, nv), 1e-4) : s;
    float AF = 1.0 / (1.0 + EON_C1 * r);
    float single = AF * (1.0 + r * sOverT);
    float avgE = AF * (1.0 + EON_C2 * r);
    vec3 msColor = clamp(rho, 0.0, 1.0) * avgE / max(vec3(1.0) - rho * (1.0 - avgE), vec3(1e-4));
    float multi = max(1.0 - eonAlbedo(nv, r), 1e-6) * max(1.0 - eonAlbedo(nl, r), 1e-6) / max(1.0 - avgE, 1e-6);
    if (r < 1e-3) multi = 0.0;
    // rho * faktor = rho * single + msColor * multi
    return max(vec3(single) + msColor * multi / max(rho, vec3(1e-4)), vec3(0.0));
}

// Direct diffuse term used by the sun/moon. Pure Lambert keeps the full contrast of the normal map;
// the soft wrap flattens it.
float diffuseDirect(vec3 n, vec3 l) {
#if DIRECT_DIFFUSE_LAMBERT
    return diffuseLambert(n, l);
#else
    return diffuseSoft(n, l);
#endif
}

// Sky ambient inside shadow is multiplied by Lambert, so shadowed areas keep the relief of the
// normal map instead of turning flat. Returns a factor <= 1 for the SKY ambient only.
float shadowLambertFactor(float shadow, float lambert, float skyLightmap) {
    float inShadow = (1.0 - shadow) * smoothstep(0.3, 0.9, skyLightmap);
    // SHADOW_SKY_KEEP: the sky ambient inside shadow is not held up, it is cut by (1 - keep) on top of the Lambert term
    return mix(1.0, mix(1.0 - SHADOW_LAMBERT_STRENGTH, 1.0, lambert) * SHADOW_SKY_KEEP, inShadow);
}

#endif
