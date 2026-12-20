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
// Water surface height (absolute y) used when the camera is UNDER water: there is no water mask in those
// passes, so the depth below the surface is taken from a fixed level. 62.9 = top of sea level water.
#define WATER_SURFACE_Y 62.9
// WaterDepth = depth of the water SURFACE seen at a pixel (engine buffer, the one WaterExtinction reads; added to the
// DeferredWater and SurfaceRadiance materials on free slots). With it every water body is measured where it really is
// (sea, cave pool, mountain lake, waterfall), no sea level needed. WATER_SURFACE_Y is only the fallback when the buffer is
// not valid at a pixel. WATER_DEBUG 3 in the water pass shows which one is used.
#define WATER_DEPTH_ENABLED 1
bool waterDepthValid(float wd, float sceneDepth) {
    // a cleared texel reads 1 (or 0): neither is a surface. A real surface is in front of (or at) what the scene depth holds.
    // wd < 1 only (sky / cleared = 1): 0.9999 rejected every surface farther than a few hundred blocks. The tolerance covers the rounding of the
    // WaterDepth texture: far away one step of it is several blocks, so the surface can read a little behind the bed.
    return wd > 0.01 && wd < 0.999999 && wd <= sceneDepth + 6e-5;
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
