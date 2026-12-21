#ifndef WATER_COMMON_INCLUDED
#define WATER_COMMON_INCLUDED

// Shared by the water prepass (wave normals) and the deferred water pass (caustics).
// The caustics texture (textures/rand.png) is 8 layers of 512 px:
//   0 = 4 water normal maps (2x2 x 256 px)   1 = cloud Worley volume   3 = noise
//   2, 5 = caustic patterns (the only two used)
//   4 = baked cloud density, 6 = baked cloud sun light (16 bit, see clouds.glsl / tools/bake_clouds.py)
//   7 = free

#ifndef WAVE_WORLD_SIGN
#define WAVE_WORLD_SIGN -1.0      // clouds.glsl uses relPos - WorldOrigin; flip to 1.0 if water patterns slide with the camera
#endif
#ifndef WATER_IOR
#define WATER_IOR 1.33
#endif
// Fix 87: there is no estimated water height any more (g_uwSurfY is gone). Under water the window uses the real WaterDepth point or a view-direction-only lookup.
#define UW_WINDOW_MIN_Y 0.0         // under water: a ray of the open sky that points up more than this belongs to the window / total reflection zone (final pass AND water pass)
// Fix 91: no height anywhere under water. The Snell window uses the normal of the water surface pass (G-buffer, like Mirai).
#define UW_SURF_NORMAL_MIN 0.5      // |normal.y| above this = a water surface normal was written at the texel (a cleared texel has none)
#define UW_MIRROR_ORIGIN_DIST 4.0   // blocks: where the mirror trace under water starts when no WaterDepth point exists (origin of the ray only, nothing is detected)
#define UW_SNELL_DEBUG 0            // 1 = green: window waves from the REAL surface, red: no surface texel from below (view direction lookup)

// WaterDepth = depth of the water SURFACE seen at a pixel (engine buffer, the one WaterExtinction reads; added to the
// DeferredWater and SurfaceRadiance materials on free slots). With it every water body is measured where it really is
// (sea, cave pool, mountain lake, waterfall), no sea level needed. WATER_SURFACE_Y is only the fallback when the buffer is
// not valid at a pixel. WATER_DEBUG 3 in the water pass shows which one is used.
#define WATER_DEPTH_ENABLED 1
// 1 = Mirai: WHICH pixels are water comes from the water body mask (SpecularLighting.r < 1, the caustics pass writes it for exactly the pixels of the
// water mesh) and not from a comparison of two depth buffers. WaterDepth only gives the POSITION of the surface of a pixel the mask already
// calls water. The depth comparison flipped along every waterline / shore with the TAA jitter (the water edge changed shape while moving).
#define WATER_DETECT_MIRAI 0   // fix 83: 0 again. With 1 the water was lost wherever the mask is not set (the sea beyond the caustics range): no surface = the mirror was
                               // traced from the BED (kelp, sand reflected instead of the sky / the far shore). WaterDepth decides, the mask only adds (fallback).
// The surface texel may be this much behind the bed point (jitter) and still count as in front of it: blocks + a share of the distance.
// waterDepthValid() is only a coarse pre-filter in depth units; far away 1.2e-3 is tens of blocks, so every user must also make this world space test.
#define WATER_SURF_TOL_ABS 0.05
#define WATER_SURF_TOL_REL 0.004
#define WATER_DEPTH_TOL 1.2e-3
bool waterDepthValid(float wd, float sceneDepth) {
    // a cleared texel reads 1 (or 0): neither is a surface. A real surface is in front of (or at) what the scene depth holds.
    // 3e-5 in depth units is only ~0.01 block at 5 blocks from the camera (depth is non linear): the TAA jitter flipped the test along every
    // waterline / shore, near the player, and the water edge changed shape from frame to frame. The exact test is made in world units by the caller.
    // 0.99999, not 0.9999: depth is non linear, 0.9999 is only a few hundred blocks away, so the far sea (the end of the world) had no surface at all
    return wd > 0.01 && wd < 0.99999 && wd <= sceneDepth + WATER_DEPTH_TOL;
}
// Snell window: wave slope multiplier seen from below (shared by the water pass and the final pass).
// 1 = same waves as above; higher = more broken window edge.
#define UW_WAVE_GAIN 1.0
#define WAVE_SPEED 1.0            // water waves AND caustics (preview slider "Kecepatan")
#define WAVE_WIND 0.5236          // wind direction in radians (30 deg)

SAMPLER2DARRAY(s_CausticsTexture);
uniform vec4 WorldOrigin;
uniform vec4 ViewPositionAndTime;   // w = waktu

// Bilinear fetch of one square tile (origin px, size px) of a layer, wrapped inside the tile:
// no bleeding into the neighbour tile, smooth even if the engine binds the texture with point sampling.
vec4 atlasBilinear(vec2 uv, int layer, ivec2 origin, int tile) {
    vec2 st = fract(uv) * float(tile) - 0.5;
    ivec2 i = ivec2(floor(st));
    vec2 f = st - vec2(i);
    // tile is a power of two (512 / 256 px of rand.png): a mask is the same as the modulo, without the integer divide
    int m = tile - 1;
    ivec2 w0 = (i + tile) & m;
    ivec2 w1 = (i + 1 + tile) & m;
    vec4 a = texelFetch(s_CausticsTexture, ivec3(origin + w0, layer), 0);
    vec4 b = texelFetch(s_CausticsTexture, ivec3(origin + ivec2(w1.x, w0.y), layer), 0);
    vec4 c = texelFetch(s_CausticsTexture, ivec3(origin + ivec2(w0.x, w1.y), layer), 0);
    vec4 d = texelFetch(s_CausticsTexture, ivec3(origin + w1, layer), 0);
    return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

#endif
