#ifndef WATER_MIRROR_FINAL
// 1 = the mirror of the water surface seen from outside (SSR of the scene + sky + clouds) is made by the FINAL pass, at full resolution, from the lit scene
// of THIS frame (no previous frame, no temporal noise) and mixed into the frame with the Fresnel weight; the water pass then only adds the sun glint.
// 0 = the old way (the water pass blends a sky mirror over the frame).
#define WATER_MIRROR_FINAL 1
#endif
#ifndef WATER_WAVES_INCLUDED
#define WATER_WAVES_INCLUDED
// include setelah water_common.glsl
// ---- Water waves: normal map atlas ---------------------------------------------------------
// Layer 0 of the caustics texture (textures/rand.png, 8 layers of 512 px) holds 4 tileable normal
// maps in a 2x2 grid of 256 px (R/G = slope x/z). Four copies with different scale, rotation and
// speed are summed (same as the Normalmap_Water_Photon_Caustics preview).
#define WAVE_ENABLED 1
#define WAVE_LAYER 0              // layer of the caustics texture that holds the normal tiles
#define WAVE_HEIGHT 0.7           // wave height (preview slider "Tinggi gelombang", 0.2 .. 1.5)
#define WAVE_SLOPE 0.32           // slope scale (preview: g *= h * 0.32)
// Fix 84: the waves of the Snell window / the mirror seen from under water are looked up at a FIXED depth below the camera's ray, not where the ray
// crosses the real (or nominal) surface. That crossing point moves with the player's height (dist = (surface - camY) / ray.y), so the pattern slid
// when the player went up or down. Now the lookup is xz = ray.xz * (UW_SNELL_FIXED_DEPTH / ray.y) + world xz: it only depends on the view direction
// and the horizontal position, never on the height. 0 = old behaviour.
// Fix 85: the mirror of the surface seen from below (total reflection of the under water scene, SSR + the medium) is made by the FINAL pass for the pixels of the
// open sky window / total reflection zone (depth >= 1, ray going up), like WATER_MIRROR_FINAL does from above: the water pass has no lit scene colour, so it could
// only mirror the flat medium colour. There the water pass gives alpha 0. 0 = old (water pass mirror only, no SSR below the surface).
#ifndef UW_MIRROR_FINAL
#define UW_MIRROR_FINAL 1
#endif
#ifndef UW_SNELL_STATIC
#define UW_SNELL_STATIC 1
#endif
#ifndef UW_SNELL_FIXED_DEPTH
#define UW_SNELL_FIXED_DEPTH 6.0   // blocks (scale of the pattern: bigger = the waves look further away / smaller)
#endif
#define WAVE_FADE_START 70.0      // blocks: waves start to flatten
#define WAVE_FADE_END 220.0       // blocks: flat water (no mip maps in the atlas, so far waves would sparkle)


// one 256 px normal tile of the atlas (wrapped inside its own tile)
vec2 waveTile(vec2 uv, int sub) {
    int tile = textureSize(s_CausticsTexture, 0).x / 2;
    return atlasBilinear(uv, WAVE_LAYER, ivec2(sub & 1, sub >> 1) * tile, tile).rg * 2.0 - 1.0;
}

vec2 waveLayer(vec2 p, int sub, float size, float ang, float spd, float t) {
    float a = WAVE_WIND + ang;
    float c = cos(a);
    float sn = sin(a);
    mat2 M = mat2(c, -sn, sn, c);
    vec2 q = M * p / size - vec2(spd * WAVE_SPEED * t / size, 0.0);
    return waveTile(q, sub) * M;
}

// p = absolute world xz in blocks. Returns the perturbed normal of an upward facing surface.
vec3 waveNormal(vec2 p, float t) {
    vec2 g = waveLayer(p, 0, 17.0, 0.0, 1.5, t) * 0.9
           + waveLayer(p, 1, 11.0, 0.45, 1.1, t) * 0.7
           + waveLayer(p, 2, 6.5, -0.6, 0.85, t) * 0.5
           + waveLayer(p, 3, 3.7, 1.1, 0.6, t) * 0.35;
    g *= WAVE_HEIGHT * WAVE_SLOPE;
    return normalize(vec3(-g.x, 1.0, -g.y));
}

// Smooth version for refraction: the two big wave layers always, the two small fast ones scaled by (1 - soft).
// Small, fast ripples make the bent bed jitter; big slow ones make it sway.
vec3 waveNormalSoft(vec2 p, float t, float soft) {
    vec2 g = waveLayer(p, 0, 17.0, 0.0, 1.5, t) * 0.9
           + waveLayer(p, 1, 11.0, 0.45, 1.1, t) * 0.7
           + (waveLayer(p, 2, 6.5, -0.6, 0.85, t) * 0.5
           +  waveLayer(p, 3, 3.7, 1.1, 0.6, t) * 0.35) * (1.0 - soft);
    g *= WAVE_HEIGHT * WAVE_SLOPE;
    return normalize(vec3(-g.x, 1.0, -g.y));
}

#endif
