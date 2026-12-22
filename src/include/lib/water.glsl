#ifndef WATER_INCLUDED
#define WATER_INCLUDED

// Air: SATU medium untuk semua pass (dari luar dan dari dalam air).
//   warna = warna * T + FOG * (1 - T),  T = exp(-WATER_EXT * jarak di dalam air)
//   jarak tak hingga (tidak ada geometri) = FOG murni, jadi terrain jauh dan "langit" air menyatu.
// Perlu uniform SunDir, SunColor.

#include "common.glsl"
#include "atmosphere.glsl"
#include "lighting.glsl"

#define WATER_EXT vec3(0.85, 0.28, 0.20)                    // Mirai
#define WATER_SCATTER vec3(0.000203, 0.060810, 0.135335)    // Mirai
#define WATER_FOG_BRIGHT 0.30
#define WATER_IOR 1.333
#define WATER_WINDOW_EDGE 0.60    // fix 102: soft rim of the Snell window (cos of the refracted angle). 0.20 (fix 100) was ~1 degree wide = a hard edge; 0.60 = ~10 degrees
#define WATER_WINDOW_FLAT 0.65    // fix 102: how much the wave normal is flattened for the window test (0 = raw wave normal, 1 = flat surface). Raw waves cut the edge into jagged blobs
#define WATER_WINDOW_HAZE 0.40    // fix 102: sky seen through the window is hazed by the water between the camera and the surface (0 = off); blends window and water colour
// Fix 97: under water the surface colour (water fog where SSR misses, SSR where it hits) is composed in ONE place, DeferredIndirectSpecular,
// so the water pass can no longer cover the reflection with fog. 0 = fix 93 behaviour (both passes).
#define UW_MIRROR_IN_SPECULAR 1
#define UW_ALPHA_CAP 1.0          // fix 101: solid outside the Snell window
#define WATER_SNELL_TOP_ONLY 0    // 0 = Mirai (semua sisi air), 1 = hanya permukaan datar

#ifdef WATER_EYE_UNIFORM
uniform vec4 CameraLightIntensity;
#endif

float waterEye() {
#ifdef WATER_EYE_UNIFORM
    return clamp(CameraLightIntensity.y, 0.05, 1.0);
#else
    return 1.0;
#endif
}

// Warna fog = SEUS (kode shader sebelumnya, uwSeusFogColor): hue (0.05, 0.8, 1.0), lebih gelap kalau melihat ke bawah, redup oleh cahaya di mata,
// biru gelap makin dalam, kilau menuju matahari. dir = arah sinar (kamera -> piksel).
#define UW_FOG_HUE vec3(0.05, 0.80, 1.00)
#define UW_FOG_BRIGHT 0.22        // kecerahan warna fog x cahaya medium (siang / malam / hujan ikut)
#define UW_FOG_DOWN_MIN 0.45      // lantai faktor gelap-ke-bawah (dir.y * 0.5 + 0.5)
#define UW_EYE_MIN 0.30           // lantai cahaya mata
#define UW_DEPTH_TINT vec3(0.396, 0.7128, 0.99)
#define UW_SUN_SCATTER 1.5        // kilau fog menuju matahari: kenaikan di tengah lobus (1 + ini); lobus halus, tanpa piringan rata
#define UW_SUN_LOBE 5.0           // makin besar = lobus makin sempit
#define UW_SUN_IOR 1.33
vec3 waterFogColor(vec3 dir) {
    vec3 sun, sky;
    calcBaseLighting(SunDir.xyz, -SunDir.xyz, SunColor.r, sun, sky);
    float lum = luminance(sun) + luminance(sky);
    float eye = max(waterEye(), UW_EYE_MIN);
    float upK = max(dir.y * 0.5 + 0.5, UW_FOG_DOWN_MIN);
    vec3 col = UW_FOG_HUE * (lum * UW_FOG_BRIGHT * upK);
    // kilau menuju matahari: sinar matahari di dalam air melawan arah pandang
    vec3 sunW = refract(-gLig, vec3(0.0, 1.0, 0.0), 1.0 / UW_SUN_IOR);
    // lobus cos^n menuju matahari. Dulu 1 / (x * 20 + 0.1) dibatasi 8: di seluruh kerucut ~50 derajat nilainya TERPOTONG di batas itu = piringan
    // terang yang rata dengan tepi lembut (bulatan seperti digambar), dan ia jadi dobel karena warna fog dipakai di pass akhir dan pass air.
    float lobe = pow(clamp(0.5 - 0.5 * dot(sunW, dir), 0.0, 1.0), UW_SUN_LOBE);
    float sunK = smoothstep(0.0, 0.25, gLig.y) * (1.0 - 0.95 * gWet);
    col *= 1.0 + UW_SUN_SCATTER * lobe * sunK;
    col *= eye;
    col *= pow(UW_DEPTH_TINT, vec3(0.2 + (1.0 - eye)));
    return col;
}
// tanpa arah (mendatar)
vec3 waterFogColor() { return waterFogColor(vec3(0.0, 0.0, 1.0)); }

vec3 waterTransmittance(float d) {
    return exp(-WATER_EXT * max(d, 0.0));
}

// fix 106: visibility under water. 1 = Mirai's coefficients (far things melt into the fog colour within ~10 blocks); < 1 = see further.
#define WATER_VIS_SCALE 0.55
vec3 waterFog(vec3 color, float d, vec3 dir) {
    vec3 t = exp(-WATER_EXT * max(d, 0.0) * WATER_VIS_SCALE);
    return color * t + waterFogColor(dir) * (1.0 - t);
}
vec3 waterFog(vec3 color, float d) { return waterFog(color, d, vec3(0.0, 0.0, 1.0)); }

// Opacity of the water surface seen from below. 0 = window (air / sky seen through), 1 = mirror of the water body.
// fix 102: smooth. (1) the wave normal is partly flattened, so the rim follows the big shape of the surface and not every ripple;
// (2) the rim is wide (WATER_WINDOW_EDGE); (3) the real dielectric Fresnel (water -> air, unpolarised) is the floor, so the surface
// already reflects a little inside the window and climbs smoothly to 1 at the critical angle.
// fix 107: alpha of the water surface seen from below = the OLD shader's (fix 83): the exact unpolarised Fresnel of water -> air (1.0 beyond the critical angle, total internal
// reflection), plus the soft edge of the Snell cone (sin^2 of the refracted angle from WATER_RIM_START to 1). The surface is then blended as
//   result = dst * (1 - F) + mirror * F
// (DeferredWater makes dst * (1 - F), DeferredIndirectSpecular adds mirror * F). The wave normal is partly flattened (WATER_WINDOW_FLAT) so the rim is not cut into blobs.
#define UW_SURF_DEBUG 0            // fix 109: water surface seen from below: 1 = alpha a (Fresnel + rim) as grey, 2 = SSR confidence as grey, 3 = SSR weight used as grey, 4 = mirror colour at alpha 1, 5 = raw SSR colour where there is a hit (nothing else drawn there)
#define UW_RIPPLE 2.5              // ripple contrast of the mirror seen from below (0 = off)
#define WATER_RIM_START 0.78       // old SNELL_EDGE_START
float waterFresnelFromBelow(float nDotV, float ior) {
    float sin2t = ior * ior * (1.0 - nDotV * nDotV);
    if (sin2t >= 1.0) return 1.0;
    float cosT = sqrt(1.0 - sin2t);
    float rs = (ior * nDotV - cosT) / (ior * nDotV + cosT);
    float rp = (ior * cosT - nDotV) / (ior * cosT + nDotV);
    return clamp(0.5 * (rs * rs + rp * rp), 0.0, 1.0);
}
// normal facing the camera, partly flattened
vec3 waterUwNormal(vec3 n, vec3 dir) {
    if (dot(n, dir) > 0.0) n = -n;
    vec3 flatN = vec3(0.0, n.y < 0.0 ? -1.0 : 1.0, 0.0);
    n = normalize(mix(n, flatN, WATER_WINDOW_FLAT));
    if (dot(n, dir) > 0.0) n = -n;
    return n;
}
float waterSnellRim(vec3 n, vec3 dir) {
    float cosi = clamp(-dot(waterUwNormal(n, dir), dir), 0.0, 1.0);
    return smoothstep(WATER_RIM_START, 1.0, WATER_IOR * WATER_IOR * (1.0 - cosi * cosi));
}
// every pixel the water pass touches under water, but not the water surface itself
float waterWindowAlpha(vec3 n, vec3 dir) {
    return waterSnellRim(n, dir);
}
// the water SURFACE pixel seen from below
float waterSurfaceAlpha(vec3 n, vec3 dir, float dist) {
    float cosi = clamp(-dot(waterUwNormal(n, dir), dir), 0.0, 1.0);
    return max(waterFresnelFromBelow(cosi, WATER_IOR), waterSnellRim(n, dir));
}

// fix 104: Fresnel of the water surface seen from above + sky visibility. SHARED by DeferredWater (alpha) and DeferredIndirectSpecular (the reflection that is
// added after the SSR pass), so the two passes agree: the water pass makes the body transparent by (1 - F), the specular pass adds F * reflection.
#define WATER_SURF_F0 0.02             // real water
#define WATER_REFL_STRENGTH 1.0        // > 1 = stronger reflection AND more opaque water
float waterReflFresnel(vec3 n, vec3 dir) {
    float nDotV = clamp01(dot(n, -dir));
    return clamp01((WATER_SURF_F0 + (1.0 - WATER_SURF_F0) * pow(1.0 - nDotV, 5.0)) * WATER_REFL_STRENGTH);
}
// fix 106: no dependence on the ray elevation any more (R.y near 0 = far water near the horizon, side of a water column: that gave a reflection of ZERO
// while the Fresnel was already ~1 = opaque black). Below the horizon the sky is clamped to the horizon colour (analyticReflSky); only the sky light
// of the pixel decides, and never to zero (WATER_REFL_VIS_MIN: covered water still reflects a little).
#define WATER_REFL_VIS_MIN 0.20
float waterReflVis(vec3 R, float skyLm) {
    return mix(WATER_REFL_VIS_MIN, 1.0, smoothstep(0.5, 1.0, skyLm));
}

// fix 102: haze of the water between the camera and the surface, for the sky seen through the window. 0 = clear, up to WATER_WINDOW_HAZE.
float waterWindowHaze(float dist) {
    return WATER_WINDOW_HAZE * (1.0 - luminance(waterTransmittance(dist)));
}

// WaterDepth = depth permukaan air; valid kalau ada di depan geometri di belakangnya.
bool waterDepthValid(float wd, float sceneDepth) {
    return wd > 0.01 && wd < 0.9999 && wd <= sceneDepth + 3e-5;
}

#endif
