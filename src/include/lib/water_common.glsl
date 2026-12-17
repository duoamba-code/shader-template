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
// 1 = the surface height is ESTIMATED while the camera is under water (lib/water_level.glsl), 0 = always WATER_SURFACE_Y.
// Set 0 and put your world's sea level (top of the water, absolute y, e.g. 6.9) in WATER_SURFACE_Y if the sea level is fixed.
#define WATER_LEVEL_MODE 1
// Surface height ABOVE THE CAMERA in blocks (camera relative), set once per pixel by estimateUwSurfRel() when under water.
// Shared by the final pass, the water pass and the volumetric rays.
float gUwSurfRel = 3.0;
// Snell window: wave slope multiplier seen from below (shared by the water pass and the final pass).
// 1 = same waves as above; higher = more broken window edge.
#define UW_WAVE_GAIN 2.4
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
