#ifndef AMBIENT_INCLUDED
#define AMBIENT_INCLUDED

// Needs this uniform declared by the including shader:
//   AmbientLightParams

#include "common.glsl"

#define NETHER_AMBIENT_SCALE 10.0
#define END_AMBIENT_SCALE 0.25

// albedo.a carries the vanilla ambient occlusion, which is ignored unless USE_VANILLA_AO is 1.
//
// Hemisphere sky ambient: faces pointing up get the full sky light, sides and undersides less.
// This takes over the per-face shading that came with the vanilla AO, and because it uses the
// normal-mapped normal it also shows the relief of the normal map inside shadow.
// fix 228: sky bounce dipisah supaya koreksi bayangan (pass directional) tidak ikut meredamnya
vec3 calcSkyBounce(vec3 scatterColor, float skyLightmap, vec3 normal) {
    // skylight lebih landai daripada kuadrat (bayangan dan teras ikut terisi), tetap nol di gua
    float reach = skyLightmap * smoothstep(0.0, 0.5, skyLightmap);
    float down = mix(0.5 - 0.5 * normal.y, 1.0, SKY_BOUNCE_FILL);
    return scatterColor * SKY_BOUNCE_TINT * (reach * down * SKY_AMBIENT_MULTIPLIER * SKY_BOUNCE_STRENGTH);
}

vec3 calcSkyAmbientOverworld(vec3 scatterColor, float skyLightmap, vec3 normal) {
    float up = normal.y * 0.5 + 0.5;
    float hemi = mix(1.0 - HEMI_AMBIENT_STRENGTH, 1.0, up);
    vec3 skyAmbient = scatterColor * skyLightmap * skyLightmap * SKY_AMBIENT_MULTIPLIER;
    // engine floor: kept by day, mostly removed at night so covered places are really darker than open ones
    float floorKeep = mix(1.0, NIGHT_AMBIENT_FLOOR_KEEP, nightFromScatter(scatterColor));
    return max(skyAmbient, vec3(AmbientLightParams.a * ENGINE_AMBIENT_FLOOR * floorKeep)) * hemi + calcSkyBounce(scatterColor, skyLightmap, normal);
}

// fix 218: daun tipis menerima cahaya langit dari dua sisi, jadi sisi bawahnya tidak hitam
vec3 foliageNormal(vec3 n, float subsurface) {
    vec3 v = mix(n, vec3(0.0, 1.0, 0.0), 0.75 * clamp(subsurface, 0.0, 1.0));
    return v / max(length(v), 1e-4);
}

vec3 calcAmbientLightOverworld(
    vec4 albedo,
    vec3 blockAmbient,
    vec3 scatterColor,
    float skyLightmap,
    vec3 normal
) {
    float ao = vanillaAOTerm(albedo.a);
    vec3 ambientLight = albedo.rgb * calcSkyAmbientOverworld(scatterColor, skyLightmap, normal)
        * (ao * ao);
    ambientLight += albedo.rgb * blockAmbient * ao;

    return ambientLight * AMBIENT_LIGHT_MULTIPLIER;
}

vec3 calcAmbientLightNether(vec4 albedo, vec3 blockAmbient) {
    vec3 ambientLight = albedo.rgb * vec3(AmbientLightParams.a * vanillaAOTerm(albedo.a) * vanillaAOTerm(albedo.a)
        * NETHER_AMBIENT_SCALE);
    ambientLight += albedo.rgb * blockAmbient * vanillaAOTerm(albedo.a);

    return ambientLight * AMBIENT_LIGHT_MULTIPLIER;
}

vec3 calcAmbientLightEnd(vec4 albedo, vec3 blockAmbient) {
    vec3 ambientLight = albedo.rgb * vec3(AmbientLightParams.a * vanillaAOTerm(albedo.a) * vanillaAOTerm(albedo.a)
        * END_AMBIENT_SCALE);
    ambientLight += albedo.rgb * blockAmbient * vanillaAOTerm(albedo.a);

    return ambientLight * AMBIENT_LIGHT_MULTIPLIER;
}

#endif
