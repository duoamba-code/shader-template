#ifndef WATER_MEDIUM_INCLUDED
#define WATER_MEDIUM_INCLUDED

// ---------------------------------------------------------------------------------------------
// Water as a participating medium (physically based fog for everything seen THROUGH water).
//
// ONE set of functions is used both when the camera is inside the water (fog.glsl: applyAerial,
// calcSkyOrFogColor, ...) and when the camera is outside and looks at the bed through the surface
// (deferred_water.glsl). Same coefficients, same in-scatter light, same formula: the fog of a
// given path length through water is identical from both sides.
//
//   transmittance   T = exp(-sigmaT * d)                      sigmaT = sigmaA + sigmaS   (Beer-Lambert)
//   in-scatter      L = Lmedium * (sigmaS / sigmaT) * (1 - T) single scattering, isotropic
//   fogged colour     = colour * T + L
//
// The game's own distance fog is NOT used under water any more.
//
// Needs gLig / gWet (setupAtmosphere) and atmSunlightColor() (atmosphere.glsl): include after it.
// ---------------------------------------------------------------------------------------------
#define WATER_SIGMA_A vec3(0.100, 0.032, 0.020)   // absorption per block (red dies first)
#define WATER_SIGMA_S vec3(0.015, 0.035, 0.050) // scattering per block (blue scatters most)
#define WATER_SIGMA_T (WATER_SIGMA_A + WATER_SIGMA_S)
#define WATER_SKY_BLOCKS 15.0      // water depth (blocks) at which the sky light reaches 0
#define WATER_SUN_PATH 0.35        // share of the vertical depth that counts for the light reaching a surface
#define WATER_MED_GAIN 0.48        // brightness of the in-scattered light (the medium radiance)
#define WATER_MED_SUN 3.0          // sun share of the light entering the water
#define WATER_MED_SKY 1.0          // sky share

float waterAvg(vec3 v) { return dot(v, vec3(1.0 / 3.0)); }

vec3 waterTransmittance(float d) {
    return exp(-WATER_SIGMA_T * max(d, 0.0));
}

// Light that reaches a surface at depth `depth` blocks below the water level (illumination, not view fog).
vec3 waterLightAtten(float depth) {
    return exp(-WATER_SIGMA_A * max(depth, 0.0) * WATER_SUN_PATH);
}

// Extra darkening of everything below the surface, from the sun: the bent sun ray travels depth / sin(elevation) blocks through the
// water before it reaches a point (low sun = long path = dark), red dies first. Used for the camera inside AND outside the water.
// The fog takes over what it hides: where the water in front of the point is already thick (fogPath) the scene is not darkened
// a second time, only as much as the fog still lets it show.
#define WATER_DARKEN_STRENGTH 0.85   // 0 = off, 1 = full
#define WATER_DARKEN_RATE 0.9        // extinction of the sun path per block (times WATER_SIGMA_T)
vec3 waterSceneDarken(float depth, float sunDown, float fogPath) {
    float path = max(depth, 0.0) / max(sunDown, 0.15);
    vec3 dark = exp(-WATER_SIGMA_T * path * WATER_DARKEN_RATE);
    dark = mix(vec3(1.0), dark, WATER_DARKEN_STRENGTH);
    float visible = waterAvg(waterTransmittance(fogPath));   // 1 = no fog in front, 0 = the fog hides the scene
    return mix(vec3(1.0), dark, visible);
}

// Radiance of the water body (what the scattering particles send to the eye), per unit (sigmaS / sigmaT).
// dir = direction the camera looks / the ray travels: the medium is a bit brighter looking up.
vec3 waterMediumLight(vec3 dir) {
    float sunUp = smoothstep(0.0, 0.25, gLig.y);
    vec3 sun = atmSunlightColor(gLig) * sunUp * (0.35 + 0.65 * max(gLig.y, 0.0)) * WATER_MED_SUN;
    vec3 sky = vec3(0.30, 0.38, 0.52) * (0.15 + 0.85 * smoothstep(-0.1, 0.3, gLig.y)) * WATER_MED_SKY;
    float rain = 1.0 - 0.5 * gWet;
    float dirK = mix(0.75, 1.15, clamp(dir.y * 0.5 + 0.5, 0.0, 1.0));
    vec3 night = vec3(0.006, 0.009, 0.016) * (1.0 - smoothstep(-0.22, 0.02, gLig.y));
    return (sun + sky) * rain * dirK * WATER_MED_GAIN + night;
}

// Colour of water seen at infinite distance (nothing behind it): what the medium alone shows.
vec3 waterFogColor(vec3 dir) {
    return waterMediumLight(dir) * (WATER_SIGMA_S / WATER_SIGMA_T);
}

// In-scattered radiance along a path of d blocks.
vec3 waterInscatter(float d, vec3 dir) {
    return waterMediumLight(dir) * (WATER_SIGMA_S / WATER_SIGMA_T) * (1.0 - waterTransmittance(d));
}

// Direct light is the brightest part of a lit surface (HDR) and used to punch through the fog far away. The part of the
// colour above 1.0 (the sun) is attenuated faster than the ambient part, so the distance fog stays on top of it.
#define WATER_DIRECT_EXTRA 0.07      // extra extinction per block for the HDR (direct light) share of a colour

vec3 waterSoftenDirect(vec3 color, float d) {
    float l = max(dot(color, vec3(0.2126, 0.7152, 0.0722)), 1e-4);
    float over = max(l - 1.0, 0.0);
    float k = exp(-WATER_DIRECT_EXTRA * max(d, 0.0));
    return color * ((min(l, 1.0) + over * k) / l);
}

vec3 applyWaterFog(vec3 color, float d, vec3 dir) {
    color = waterSoftenDirect(color, d);
    return color * waterTransmittance(d) + waterInscatter(d, dir);
}

// Fresnel of the water surface seen FROM BELOW (water -> air), unpolarised, exact: 1.0 beyond the critical
// angle (total internal reflection). nDotV = cos of the angle to the surface normal.
float waterFresnelFromBelow(float nDotV, float ior) {
    float sin2t = ior * ior * (1.0 - nDotV * nDotV);
    if (sin2t >= 1.0) return 1.0;
    float cosT = sqrt(1.0 - sin2t);
    float rs = (ior * nDotV - cosT) / (ior * nDotV + cosT);
    float rp = (ior * cosT - nDotV) / (ior * cosT + nDotV);
    return clamp(0.5 * (rs * rs + rp * rp), 0.0, 1.0);
}

#endif
