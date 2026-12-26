#ifndef MATERIALS_INCLUDED
#define MATERIALS_INCLUDED

#ifndef NORMAL_STRENGTH
#define NORMAL_STRENGTH 0.90
#endif

// ---- Parallax occlusion mapping (terrain prepass, textures that have a heightmap) ----------
// POM_ENABLED and POM_DEPTH are set in common.glsl (forward passes need it from here).
#include "lib/common.glsl"
#define POM_MIN_STEPS 6         // ray-march layers when the shift is tiny (the binary refine makes the hit exact)
#define POM_MAX_STEPS (POM_QUALITY == 1 ? 10 : (POM_QUALITY == 2 ? 16 : 28))        // ray-march layers at grazing angles
#define POM_STEPS_PER_TEXEL 0.47 // layers per texel of parallax shift (more shift in texels = more layers)
#define POM_HIRES_BLUR 0.5      // blur of the height lookups on 64x+ textures (mip bias per doubling above 32px)
#define POM_REFINE_STEPS 5      // binary search steps after the linear search (exact hit, no banding)
#define POM_FADE_START (POM_DISTANCE * 0.5)     // blocks: full effect up to here
#define POM_FADE_END POM_DISTANCE       // blocks: off beyond here
#define POM_MAX_SHIFT 0.60      // max parallax shift in tiles (only reached at very grazing angles; a lower value bent the lines, see below)
#define POM_MIN_VN 0.06         // no parallax below this cos(view, normal)
#define POM_GRAZE_VN 0.22       // between POM_MIN_VN and this the depth fades in. The shift depth * V.xy / V.n of a flat face is a projective map (lines stay
                                // straight); any depth gain that changes with the angle from pixel to pixel (this fade, POM_MAX_SHIFT) bends the lines,
                                // so both only act at really grazing angles now (they used to start at cos 0.45 and 0.34 tiles)
#define POM_OUTWARD 0.5         // 0.5 = the MEAN level of the relief stays on the face (texels at mean height do not shift at all, so the picture does
                                // not zoom / swim when the camera moves); highs stand out, lows sink. 1 = everything outside, 0 = old: everything inside.
                                // 1 = the relief stands OUT of the block face (the ray enters at the top of the relief, height above the face; the lowest
                                // texels sit on the face), 0 = the old way: the surface sinks into the block. Between = half and half
#define POM_AO 0.60             // ambient occlusion from the depth of the hit (0 = off)
#define POM_ALBEDO_DARKEN 0.25  // extra albedo darkening in deep texels
#define POM_TAA_JITTER 0        // 1 = per pixel noise on the ray start (not needed with the refine steps)
#define POM_HEIGHT_INVERT 0     // 1 if your heightmaps are black = high

// ---- Adaptive POM: it looks at the texture and picks the source of the height by itself ----------
//   1. heightmap (grey)  : a heightmap flag, OR a grey texture in the normal slot (tolerant grey test)
//   2. RGB normal map    : the height is rebuilt from the slopes (POM_NORMAL_*)
//   3. nothing at all    : height from the brightness of the colour texture (POM_ALBEDO_FALLBACK), so plain 16x packs
//                          without any PBR data still get relief (dark mortar / cracks = deep, bright = raised)
#define POM_ALBEDO_FALLBACK POM_USE_ALBEDO
#define POM_ALBEDO_GAIN 8.0         // brightness difference -> depth contrast
#define POM_ALBEDO_DEPTH 0.8        // depth multiplier of the brightness height (x POM_DEPTH)
#define POM_GREY_TOLERANCE 0.012    // max channel difference (~3/255) that still counts as a grey texel
// Low resolution tiles need more depth (in blocks) to show the same relief in texels: 16px -> x1.6,
// 64px and above -> x1 (hi-res look unchanged).
#define POM_LOWRES_DEPTH_MUL 1.0
#define POM_LOWRES_PX_FULL 64.0

// ---- RGB normal map without a heightmap (pebbles, cobble, rounded stones...) ----------------
// The height is rebuilt by INTEGRATING the slopes of the normal map along several rays (not by
// looking for dents), so a pebble becomes a real rounded dome: round top, steep flanks, deep gaps.
// ---- Colour-encoded edge normals (typical 16x / 32x pixel-art packs) ------------------------------------------
// Each texel stores how much higher it is than its 4 neighbours (g = +u, a = -u, b = +v, r = -v, 0.5 = flat). The
// height is rebuilt by walking POM_ENC_RADIUS texels in the 4 axis directions and summing those differences.
// Before v10 these textures got NO parallax at all (only the normal map), which is why 16x showed no POM.
#define POM_ENC_HEIGHT 0            // 1 = rebuild the height from the edge texels, 0 = use the brightness of the colour texture
#define POM_ENC_RADIUS 3            // texels walked per direction (4 dirs x RADIUS texel fetches per height lookup)
#define POM_ENC_GAIN 3.0            // height -> depth contrast (higher = deeper gaps)
#define POM_ENC_DEPTH 1.0           // depth multiplier (x POM_DEPTH)
#define POM_ENC_INVERT 0            // 1 if raised texels look like pits
#define POM_ENC_MAX_STEPS 14        // ray-march layers cap for these textures
#define POM_ENC_SHADOW_STEPS 4

// ---- POM self shadow: the sun is marched through the same height field (pebbles shade each other) ----
#define POM_SHADOW 1
#define POM_SHADOW_STEPS 4         // steps towards the light (heightmap textures)
#define POM_SHADOW_STEPS_NORMAL 5  // same for normal-only textures (every step costs DIRS*SAMPLES taps)
#define POM_SHADOW_SOFT 7.0        // penumbra: higher = harder edge, lower = softer
#define POM_SHADOW_STRENGTH 1.0    // 0 = off .. 1 = shadowed texels get no direct light
#define POM_SHADOW_NORMAL_TILT 1.0 // how far the normal of a shadowed texel is turned away from the light

#define POM_NORMAL_ONLY POM_USE_NORMAL       // 1 = also fake depth for textures that only have an RGB normal map
#define POM_NORMAL_ONLY_DEPTH 1.0 // depth multiplier (x POM_DEPTH) for those textures
#define POM_NORMAL_RADIUS 0.12  // integration radius in tiles: ~0.6 x the distance between two pebbles
                                //   (5 pebbles per block -> 0.12, 3 per block -> 0.20, 8 per block -> 0.08)
#define POM_NORMAL_DIRS (POM_QUALITY == 3 ? 6 : 4)       // rays per height lookup (4 = fast, 6 = default, 8 = best)
#define POM_NORMAL_SAMPLES 3    // slope samples per ray
#define POM_NORMAL_MAX_STEPS (POM_QUALITY == 1 ? 8 : (POM_QUALITY == 2 ? 12 : 18)) // ray-march layers cap for these textures (each layer costs DIRS*SAMPLES taps)
#define POM_NORMAL_GAIN 30.0    // height -> depth contrast. Higher = deeper gaps / more relief
                                //   (weak normal map -> raise it, very strong normal map -> lower it)
#define POM_NORMAL_FLIP_Y 0     // 1 if the green channel of your normal maps points the other way
#define POM_NORMAL_INVERT 0     // 1 if pebbles look like pits instead of domes
#define POM_DEBUG_HEIGHT 0      // 1 = show the rebuilt height as grey (domes must be bright)
#define POM_NORMAL_MIN_RADIUS_TEXELS 2.4 // low-res: integration radius is never smaller than this many texels (8x / 16x)
// ---- Smooth relief: bilinear filtering done by hand --------------------------------------------------------------
// The atlas is read point filtered when magnified (low-res tiles), so textureLod() on the height gives staircase
// contours. textureGather + our own weights give true bilinear heights whatever the sampler state is.
#define POM_SMOOTH 1                 // 1 = hand made bilinear on the height / brightness / normal lookups of POM
#define POM_SMOOTH_MAX_PX 96.0       // tiles up to this size (texels) use it; bigger tiles keep the old mip blurred lookup
#define POM_SMOOTH_NORMAL 0          // also for the RGB-normal height (2 gathers per tap instead of 1 fetch: heavier)
// ---- Auto relief for low-res tiles: look at what the tile really holds ----------------------------------------
// 16x packs differ a lot in how much relief their height / encoded-normal / normal data holds (a weak map gave a flat,
// invisible POM; a map with nothing in it gave none at all). Once per pixel the shader reads GRID x GRID texels of the
// tile and measures the relief of the ACTIVE source: weak -> its contrast is raised (never lowered), empty -> the
// brightness of the colour texture is used instead. Packs that already have strong relief are not touched.
#define POM_FRAME_TOLERANCE 0.30      // max difference (fraction) between the tile width and height in texels before the frame is rejected
// Pixel-art filter for the height lookups of low-res tiles: plain bilinear turns 16x texels into round blobs. The blend
// between two neighbouring texels is squeezed into a narrow band at the texel border (about one SCREEN pixel wide, never
// narrower than POM_EDGE_MIN of a texel), so every texel keeps its own flat top and the edges stay antialiased.
// 0 = plain bilinear (round), 1 = fully pixel aligned.
#define POM_PIXEL_SHARP 0.85
#define POM_EDGE_MIN 0.07
// Relief normal (light independent self shadowing): the slope of the height field at the hit point is added to the normal,
// so the lighting pass shades the sides of the relief that face away from the sun. Needs no light direction in the prepass.
#define POM_RELIEF 1
#define POM_RELIEF_MAX_PX 64.0        // tiles up to this size
#define POM_RELIEF_STRENGTH 0.45
#define POM_RELIEF_ENC 0.4            // weight when the pack already has edge encoded normals (they carry the edges too)
#define POM_RELIEF_OTHER 0.7          // weight for heightmap / RGB normal sources
#define POM_DEBUG_SHADOW 0            // 1 = show the POM self shadow factor (white = lit, dark = shadowed)
#define POM_AUTO 1
#define POM_AUTO_MAX_PX 256.0          // tiles up to this size (texels) are probed; bigger tiles keep the plain path
#define POM_AUTO_GRID 4               // GRID x GRID texel fetches per pixel
#define POM_AUTO_MAX_GAIN 8.0         // largest contrast boost
#define POM_AUTO_HEIGHT_TARGET 0.5    // heightmap range (max - min) that is left alone; less is stretched to it
#define POM_AUTO_ENC_TARGET 0.30      // rms edge step of colour-encoded normals that is left alone
#define POM_AUTO_NORMAL_TARGET 0.45   // rms slope of an RGB normal map that is left alone
#define POM_AUTO_EMPTY_HEIGHT 0.04    // below this the source holds no relief: use the colour brightness
#define POM_AUTO_EMPTY_ENC 0.015
#define POM_AUTO_EMPTY_NORMAL 0.03
#define POM_DEBUG_SOURCE 0      // 1 = colour per block: green heightmap / grey normal, blue RGB normal, yellow edge normal,
                                //     magenta colour brightness, cyan = data was empty -> brightness (POM_AUTO), red tile frame rejected, grey skipped (distance, angle, stairs...)
#define POM_DEBUG_TILE 0        // 1 = show fract(block position) as colour, to check the tile frame

const int kInvalidPBRTexture       = 0xFFFF;
const int kPBRHasMaterialTexture   = 1;
const int kPBRHasSubsurfaceChannel = 2;
const int kPBRHasNormalTexture     = 4;
const int kPBRHasHeightMapTexture  = 8;
const int kPBRHasEncNormalTexture  = 16;

// Grey test with a tolerance: compression / sRGB rounding leaves a heightmap 1-2/255 off grey, and the old exact
// r == g == b test then treated it as a normal map (no POM, garbage normals).
bool pomIsGrey(vec3 c) {
    return max(abs(c.r - c.g), abs(c.g - c.b)) < POM_GREY_TOLERANCE;
}

vec2 octWrap(vec2 v) {
    return (1.0 - abs(v.yx)) * ((2.0 * step(0.0, v)) - 1.0);
}

vec2 ndirToOctSnorm(vec3 n) {
    vec2 p = n.xy * (1.0 / (abs(n.x) + abs(n.y) + abs(n.z)));
    p = (n.z < 0.0) ? octWrap(p) : p;
    return p;
}

vec3 octToNdirSnorm(vec2 p) {
    vec3 n = vec3(p.xy, 1.0 - abs(p.x) - abs(p.y));
    n.xy = (n.z < 0.0) ? octWrap(n.xy) : n.xy;
    return normalize(n);
}

float packMetalnessSubsurface(float metalness, float subsurface) {
    if (metalness > subsurface) return 128.0 / 255.0 + 127.0 / 255.0 * metalness;
    return 127.0 / 255.0 - 127.0 / 255.0 * subsurface;
}

float unpackMetalness(float metalnessSubsurface) {
    float m = clamp(255.0 / 127.0 * (metalnessSubsurface - 128.0 / 255.0), 0.0, 1.0);
    return smoothstep(0.02, 0.60, m);   // naikkan 0.60 kalau blok yang setengah logam jadi terlalu gelap
}

float unpackSubsurface(float metalnessSubsurface) {
    return clamp(255.0 / 127.0 * (127.0 / 255.0 - metalnessSubsurface), 0.0, 1.0);
}

vec3 calcNormalFromHeightmap(sampler2D heightmapTex, vec2 heightmapUV) {
    const float kHeightMapPixelEdgeWidth     = 0.08333333333333333;
    const float kRecipHeightMapDepth         = 0.25;
    const float kNudgePixelCentreDistEpsilon = 0.0625;
    const float kNudgeUvEpsilon              = 3.814697265625e-6;

    vec2 widthHeight = vec2(textureSize(heightmapTex, 0));
    vec2 pixelCoord = heightmapUV * widthHeight;

    vec2 nudgeSampleCoord = fract(pixelCoord);

    if (abs(nudgeSampleCoord.x - 0.5) < kNudgePixelCentreDistEpsilon)
        heightmapUV.x += (nudgeSampleCoord.x > 0.5) ? kNudgeUvEpsilon : -kNudgeUvEpsilon;
    if (abs(nudgeSampleCoord.y - 0.5) < kNudgePixelCentreDistEpsilon)
        heightmapUV.y += (nudgeSampleCoord.y > 0.5) ? kNudgeUvEpsilon : -kNudgeUvEpsilon;

    vec4 heightSamples = textureGather(heightmapTex, heightmapUV, 0);
    vec2 subPixelCoord = fract(pixelCoord + 0.5);

    vec3 tNormal = vec3(0.0, 0.0, 1.0);

    vec2 axisSample = (subPixelCoord.y > 0.5) ? heightSamples.xy : heightSamples.wz;
    ivec2 axisSampleIdx = ivec2(clamp(
        vec2(subPixelCoord.x - kHeightMapPixelEdgeWidth,
            subPixelCoord.x + kHeightMapPixelEdgeWidth) * 2.0, 0.0, 1.0));
    tNormal.x = axisSample[axisSampleIdx.x] - axisSample[axisSampleIdx.y];

    axisSample = (subPixelCoord.x > 0.5) ? heightSamples.zy : heightSamples.wx;
    axisSampleIdx = ivec2(clamp(
        vec2(subPixelCoord.y - kHeightMapPixelEdgeWidth,
            subPixelCoord.y + kHeightMapPixelEdgeWidth) * 2.0, 0.0, 1.0));
    tNormal.y = axisSample[axisSampleIdx.x] - axisSample[axisSampleIdx.y];

    tNormal.z = kRecipHeightMapDepth;
    tNormal = normalize(tNormal);

    return tNormal;
}

vec3 calcNormalFromEncTexture(sampler2D matTexture, vec4 texel, vec2 normalUV) {
    const float kHeightMapPixelEdgeWidth = 0.08333333333333333;
    const float kRecipHeightMapDepth     = 0.25;
    const float kHeightMapFlattenEpsilon = 0.005;

    vec2 texelFrac = fract(normalUV * vec2(textureSize(matTexture, 0)));

    vec3 tNormal = vec3(0.0, 0.0, 1.0);
    tNormal.x = step(1.0 - kHeightMapPixelEdgeWidth, texelFrac.x) * (texel.g * 2.0 - 1.0)
        + step(texelFrac.x, kHeightMapPixelEdgeWidth) * (1.0 - texel.a * 2.0);
    tNormal.y = step(1.0 - kHeightMapPixelEdgeWidth, texelFrac.y) * (texel.b * 2.0 - 1.0)
        + step(texelFrac.y, kHeightMapPixelEdgeWidth) * (1.0 - texel.r * 2.0);
    tNormal.x = step(kHeightMapFlattenEpsilon, abs(tNormal.x)) * tNormal.x;
    tNormal.y = step(kHeightMapFlattenEpsilon, abs(tNormal.y)) * tNormal.y;
    tNormal.z = kRecipHeightMapDepth;
    tNormal = normalize(tNormal);

    return tNormal;
}

#if defined(MATERIAL_ITEM_IN_HAND_FORWARD_PBR_TEXTURED) \
    || defined(MATERIAL_ITEM_IN_HAND_PREPASS_TEXTURED) \
    || defined(MATERIAL_RENDERCHUNK_FORWARD_PBR) \
    || defined(MATERIAL_RENDERCHUNK_PREPASS) \
    || defined(MATERIAL_RENDERCHUNK_PREPASS_BILLBOARD) \
    || defined(MATERIAL_TEXTURE_SHIFT_RENDERCHUNK_PREPASS) \
    || defined(MATERIAL_SINGLE_BLOCK_FORWARD_PBR) \
    || defined(MATERIAL_SINGLE_BLOCK_PREPASS)

struct PBRTextureData {
    float colourToMaterialUvScale0;
    float colourToMaterialUvScale1;
    float colourToMaterialUvBias0;
    float colourToMaterialUvBias1;
    float colourToNormalUvScale0;
    float colourToNormalUvScale1;
    float colourToNormalUvBias0;
    float colourToNormalUvBias1;
    int flags;
    float uniformRoughness;
    float uniformEmissive;
    float uniformMetalness;
    float uniformSubsurface;
    float maxMipColour;
    float maxMipMer;
    float maxMipNormal;
};

BUFFER_RO(s_PBRData, PBRTextureData, s_PBRData1);

// gradX / gradY: screen space derivatives of the ORIGINAL uv. They keep the mip level stable when
// `uv` was moved by parallax mapping (a wrapped uv would otherwise pick a wrong mip at tile edges).
void texturePBRMaterialsGrad(
    sampler2D matTexture,
    int pbrTextureId,
    vec2 uv,
    vec2 gradX,
    vec2 gradY,
    vec3 tangent,
    vec3 bitangent,
    inout vec3 normal,
    inout vec4 mers
) {
    if (pbrTextureId == kInvalidPBRTexture) return;

    PBRTextureData pbrTextureData = s_PBRData1._data[pbrTextureId];

    mers = vec4(pbrTextureData.uniformMetalness, pbrTextureData.uniformEmissive,
        pbrTextureData.uniformRoughness, pbrTextureData.uniformSubsurface);

    vec2 materialUVScale = vec2(pbrTextureData.colourToMaterialUvScale0,
        pbrTextureData.colourToMaterialUvScale1);
    vec2 materialUVBias  = vec2(pbrTextureData.colourToMaterialUvBias0,
        pbrTextureData.colourToMaterialUvBias1);

    if ((pbrTextureData.flags & kPBRHasMaterialTexture) == kPBRHasMaterialTexture) {
        vec4 mersTex = textureGrad(matTexture, uv * materialUVScale + materialUVBias,
            gradX * materialUVScale, gradY * materialUVScale);
        mers.rgb = mersTex.rgb;
        if ((pbrTextureData.flags & kPBRHasSubsurfaceChannel) == kPBRHasSubsurfaceChannel)
            mers.a = mersTex.a;
    }

    vec2 normalUVScale = vec2(pbrTextureData.colourToNormalUvScale0,
        pbrTextureData.colourToNormalUvScale1);
    vec2 normalUVBias  = vec2(pbrTextureData.colourToNormalUvBias0,
        pbrTextureData.colourToNormalUvBias1);
    vec2 normalUV = uv * normalUVScale + normalUVBias;

    float mipFade = clamp(2.0 - min(
        pbrTextureData.maxMipNormal - pbrTextureData.maxMipColour,
        pbrTextureData.maxMipNormal
    ), 0.0, 1.0);

    bool hasNormalTex = (pbrTextureData.flags & kPBRHasNormalTexture) == kPBRHasNormalTexture;
    bool hasHeightmapTex =
        (pbrTextureData.flags & kPBRHasHeightMapTexture) == kPBRHasHeightMapTexture;
    bool hasEncNormalTex =
        (pbrTextureData.flags & kPBRHasEncNormalTexture) == kPBRHasEncNormalTexture;

    vec3 tNormal = vec3(0.0, 0.0, 1.0);

    if (hasNormalTex) {
        vec3 nTex = textureGrad(matTexture, normalUV, gradX * normalUVScale,
            gradY * normalUVScale).rgb;
        if (pomIsGrey(nTex)) {                 // grayscale in the normal slot = heightmap
            tNormal = calcNormalFromHeightmap(matTexture, normalUV);
            tNormal.xy *= mipFade;
        } else {
            tNormal = nTex * 2.0 - 1.0;
        }
    } else if (hasHeightmapTex) {
        tNormal = calcNormalFromHeightmap(matTexture, normalUV);
        tNormal.xy *= mipFade;
    } else if (hasEncNormalTex) {
        vec4 normalTex = textureLod(matTexture, normalUV, 0.0);
        if (pomIsGrey(normalTex.rgb))
            tNormal = calcNormalFromHeightmap(matTexture, normalUV);
        else
            tNormal = calcNormalFromEncTexture(matTexture, normalTex, normalUV);
        tNormal.xy *= mipFade;
    }

    if (hasNormalTex || hasHeightmapTex || hasEncNormalTex) {
        tNormal.xy *= NORMAL_STRENGTH;
        tNormal = normalize(tNormal);
        mat3 tbn = mat3(normalize(tangent), normalize(bitangent), normal);
        normal = tbn * tNormal;
    }
}

void texturePBRMaterials(
    sampler2D matTexture,
    int pbrTextureId,
    vec2 uv,
    vec3 tangent,
    vec3 bitangent,
    inout vec3 normal,
    inout vec4 mers
) {
    texturePBRMaterialsGrad(matTexture, pbrTextureId, uv, dFdx(uv), dFdy(uv),
        tangent, bitangent, normal, mers);
}

// ---------------------------------------------------------------------------------------------
// Parallax occlusion mapping (v2)
//
// Heightmap: white = top of the surface, black = POM_DEPTH blocks deep.
//
// How the tile is found (this is what removed the blue lines at the block edges):
//  * The vertex shader passes the chunk-local block position (`blockPos`, integer at block corners).
//    fract(blockPos) on the two in-plane axes is the exact tile-local coordinate of the fragment.
//  * The uv Jacobian J (uv change per block, from derivatives, snapped to an axis-aligned +-S
//    matrix) maps tile-local -> atlas uv, so the tile origin is origin = uv - J * local.
//    Nothing is guessed from a power-of-two grid, so atlas padding / odd packing cannot leak
//    neighbouring atlas tiles (normal / MER tiles are blue) into the edge pixels.
//  * Everything is marched in tile-local space and wrapped with fract(): tileable by construction.
//  * Near the tile edge the wrapped coordinate is kept a few texels inside the tile (more at higher
//    mip levels) so bilinear + mip filtering never reaches into the next atlas tile.
//
// How depth / occlusion is handled:
//  * Linear search along the view ray (more layers at grazing angles) then a binary search, so the
//    hit is exact; no layer banding, no need for noise.
//  * The parallax shift is scaled down at grazing angles instead of being clamped, so nothing
//    smears.
//  * The depth of the hit gives an ambient occlusion factor (`cavity`) for deep crevices.
//
// RGB normal maps without a heightmap: the depth is estimated from the slope field, smoothed with
// a wide bilinear kernel and soft saturated. Pebbles become gentle dents, not spikes.
// ---------------------------------------------------------------------------------------------
// One channel, bilinear, at the mip 0 of the atlas. The gather is centred on the midpoint of the 4 texels
// (floor(p) + 1) so it never depends on rounding at a texel centre.
float pomEdge(float f, float w) {
    return w >= 0.499 ? f : smoothstep(0.5 - w, 0.5 + w, f);
}

float pomBilinearGather(sampler2D tex, vec2 uv, int ch, float w) {
    vec2 sz = vec2(textureSize(tex, 0));
    vec2 p = uv * sz - 0.5;
    vec2 f = fract(p);
    f = vec2(pomEdge(f.x, w), pomEdge(f.y, w));
    vec2 c = (floor(p) + 1.0) / sz;
    // the gather component must be a compile-time constant, so branch on ch
    vec4 g;   // x = (i0,j1) y = (i1,j1) z = (i1,j0) w = (i0,j0)
    if (ch == 0)      g = textureGather(tex, c, 0);
    else if (ch == 1) g = textureGather(tex, c, 1);
    else              g = textureGather(tex, c, 2);
    return mix(mix(g.w, g.z, f.x), mix(g.x, g.y, f.x), f.y);
}

float pomNoise(vec2 fragCoord, vec4 subPixelOffset) {
    float frame = 0.0;
#if POM_TAA_JITTER
    frame = fract(subPixelOffset.x * 4096.0 + subPixelOffset.y * 2731.0) * 64.0;
#endif
    vec2 p = fragCoord + frame * 5.588238;
    return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

struct PomTile {
    vec2 origin;     // atlas uv of tile-local (0,0)
    mat2 J;          // atlas uv per unit of tile-local (columns: local x, local y)
    vec2 tilePx;     // tile size in texels of the colour atlas
    float inset;     // tile-local inset that keeps filtering inside the tile
    float hLod;      // mip bias of the height lookups (low-pass for hi-res textures)
    mat2 Rinv;       // tile-local offset per unit of atlas uv offset (uv axis -> tile-local axis)
    float nRadius;   // integration radius (tile units) of the RGB normal height: grows on low-res tiles
    float nLod;      // mip level of the slope taps (low-pass for hi-res normal maps)
    vec2 nScale;
    vec2 nBias;
    vec2 nOrigin;    // origin * nScale + nBias        (tile-local -> height / normal texture uv in ONE affine map)
    mat2 nJ;         // diag(nScale) * J
    bool fromNormal;   // height rebuilt from an RGB normal map (expensive: DIRS * SAMPLES taps)
    bool fromAlbedo;   // height from the brightness of the colour texture
    bool fromEnc;      // height rebuilt from colour-encoded edge normals (pixel art packs)
    bool smoothTex;    // height / brightness lookups use the hand made bilinear (low-res tiles)
    bool smoothNormal; // the same for the slope taps of the RGB-normal height
    vec2 texSize;      // size of the atlas texture in texels
    ivec2 encMin;      // tile corner in texels of the normal texture
    ivec2 encSize;     // tile size in texels of the normal texture
    float lumMean;     // mean brightness of the tile (the "surface level" of the albedo height)
    float autoGain;    // POM_AUTO: contrast boost of the active source (1 = none)
    float hTop;        // POM_AUTO: heightmap level that counts as the top when the range is stretched
    float edgeW;       // half width (texel fraction) of the blend band between texels; >= 0.5 = plain bilinear
};

vec2 pomTileUv(PomTile t, vec2 local) {
    vec2 l = fract(local);
    l = clamp(l, vec2(t.inset), vec2(1.0 - t.inset));
    return t.origin + t.J * l;
}

// Same position, but already in the uv space of the height / normal texture (pomTileUv(...) * nScale + nBias
// folded into one multiply-add: the hot loops do this a few hundred times per pixel).
vec2 pomTileUvN(PomTile t, vec2 local) {
    vec2 l = clamp(fract(local), vec2(t.inset), vec2(1.0 - t.inset));
    return t.nOrigin + t.nJ * l;
}

// Height (tile units, 0 = mean level, + = raised) rebuilt from an RGB normal map.
//
// Normals give the slope of the height: n.xy / n.z = -grad(h) in texture space. Along a ray of length
// R, h(p) = h(end) - integral of the slope, and the end of the ray is at the mean level on average.
// Integrating along several rays (a tapered sum, so far away parts count less) gives the height of
// a pebble as a smooth dome. Tested on synthetic pebbles: 0.88 .. 0.97 correlation with the true height.
float pomHeightFromNormals(sampler2D tex, PomTile t, vec2 local) {
    float h = 0.0;
    const float kStepAngle = 6.2831853 / float(POM_NORMAL_DIRS);
    for (int k = 0; k < POM_NORMAL_DIRS; k++) {
        float a = (float(k) + 0.5) * kStepAngle;
        vec2 dirUv = vec2(cos(a), sin(a));           // texture space: u right, v down
        vec2 dirLocal = normalize(t.Rinv * dirUv);   // the same direction in tile-local axes
        for (int i = 0; i < POM_NORMAL_SAMPLES; i++) {
            float f = (float(i) + 0.5) / float(POM_NORMAL_SAMPLES);
            float dist = t.nRadius * f;
            float w = 2.0 * (1.0 - f) * t.nRadius / float(POM_NORMAL_SAMPLES);
            vec2 tapUv = pomTileUvN(t, local + dirLocal * dist);
            vec3 n;
#if POM_SMOOTH
            if (t.smoothNormal) {
                n.xy = vec2(pomBilinearGather(tex, tapUv, 0, 1.0), pomBilinearGather(tex, tapUv, 1, 1.0)) * 2.0 - 1.0;
                n.z = sqrt(max(1.0 - dot(n.xy, n.xy), 0.0));
            } else
#endif
            n = textureLod(tex, tapUv, t.nLod).rgb * 2.0 - 1.0;
#if POM_NORMAL_FLIP_Y
            n.y = -n.y;
#endif
            h += w * dot(n.xy, dirUv) / max(n.z, 0.30);
        }
    }
    h /= float(POM_NORMAL_DIRS);
#if POM_NORMAL_INVERT
    h = -h;
#endif
    return h;
}

// texel of the colour-encoded normal texture, relative to the tile corner, wrapped inside the tile
vec4 pomFetchEnc(sampler2D tex, PomTile t, ivec2 rel) {
    ivec2 w = ((rel % t.encSize) + t.encSize) % t.encSize;
    return texelFetch(tex, t.encMin + w, 0);
}

// Height (0 = mean level, + = raised) from colour-encoded edge normals, BILINEAR between texel centres.
// Height of one texel = tapered sum of the edge steps in 4 directions (h(p) - h(p + k*d) is the sum of the steps
// between them, and far away is the mean level on average). The tapered sum over k = 1..R with weight (R - k + 1)
// is a plain convolution: texel m of the line counts with (R - m)(R - m + 1) / 2. So the 4 corners of the bilinear
// cell share their fetches: one pass along the 2 rows and one along the 2 columns (8 R fetches for all 4 corners,
// instead of 16 R for 4 separate lookups). Before this the height was constant per texel = a staircase.
float pomEncW(int m) {
    float a = float(POM_ENC_RADIUS - m);
    return (m < 0 || m >= POM_ENC_RADIUS) ? 0.0 : 0.5 * a * (a + 1.0);
}

float pomHeightFromEnc(sampler2D tex, PomTile t, vec2 local) {
    vec2 p = (t.nOrigin + t.nJ * fract(local)) * t.texSize - 0.5;   // texel centres sit on integers
    ivec2 c = ivec2(floor(p)) - t.encMin;
    vec2 f = fract(p);
    f = vec2(pomEdge(f.x, t.edgeW), pomEdge(f.y, t.edgeW));
    vec4 h = vec4(0.0);   // corners: x = (0,0)  y = (1,0)  z = (0,1)  w = (1,1)
    for (int x = 1 - POM_ENC_RADIUS; x <= POM_ENC_RADIUS; x++) {
        vec4 e0 = pomFetchEnc(tex, t, c + ivec2(x, 0));
        vec4 e1 = pomFetchEnc(tex, t, c + ivec2(x, 1));
        // +x edges (g) count from the corner towards +x, -x edges (a) towards -x
        float p0 = 2.0 * e0.g - 1.0, n0 = 2.0 * e0.a - 1.0;
        float p1 = 2.0 * e1.g - 1.0, n1 = 2.0 * e1.a - 1.0;
        h.x += p0 * pomEncW(x)     + n0 * pomEncW(-x);
        h.y += p0 * pomEncW(x - 1) + n0 * pomEncW(1 - x);
        h.z += p1 * pomEncW(x)     + n1 * pomEncW(-x);
        h.w += p1 * pomEncW(x - 1) + n1 * pomEncW(1 - x);
    }
    for (int y = 1 - POM_ENC_RADIUS; y <= POM_ENC_RADIUS; y++) {
        vec4 e0 = pomFetchEnc(tex, t, c + ivec2(0, y));
        vec4 e1 = pomFetchEnc(tex, t, c + ivec2(1, y));
        float p0 = 2.0 * e0.b - 1.0, n0 = 2.0 * e0.r - 1.0;   // +y edges (b), -y edges (r)
        float p1 = 2.0 * e1.b - 1.0, n1 = 2.0 * e1.r - 1.0;
        h.x += p0 * pomEncW(y)     + n0 * pomEncW(-y);
        h.z += p0 * pomEncW(y - 1) + n0 * pomEncW(1 - y);
        h.y += p1 * pomEncW(y)     + n1 * pomEncW(-y);
        h.w += p1 * pomEncW(y - 1) + n1 * pomEncW(1 - y);
    }
    h *= 0.25 * 2.0 / float(POM_ENC_RADIUS * (POM_ENC_RADIUS + 1));
    float r = mix(mix(h.x, h.y, f.x), mix(h.z, h.w, f.x), f.y);
#if POM_ENC_INVERT
    r = -r;
#endif
    return r;
}

// POM_AUTO: how much relief does the data of this tile hold? kind 0 = heightmap (range max - min, hTop = max),
// 1 = colour-encoded edge normals (rms of the steps), 2 = RGB normal map (rms slope). GRID x GRID point fetches, wrapped in the tile.
float pomProbe(sampler2D tex, PomTile t, int kind, out float hTop) {
    float mx = 0.0;
    float mn = 1.0;
    float acc = 0.0;
    for (int j = 0; j < POM_AUTO_GRID; j++) {
        for (int i = 0; i < POM_AUTO_GRID; i++) {
            vec2 g = (vec2(float(i), float(j)) + 0.5) / float(POM_AUTO_GRID);
            vec4 c = pomFetchEnc(tex, t, ivec2(g * vec2(t.encSize)));
            if (kind == 0) {
#if POM_HEIGHT_INVERT
                float hh = 1.0 - c.r;
#else
                float hh = c.r;
#endif
                mx = max(mx, hh);
                mn = min(mn, hh);
            } else if (kind == 1) {
                vec4 e = abs(c * 2.0 - 1.0);
                float dv = max(max(e.r, e.g), max(e.b, e.a));
                acc += dv * dv;
            } else {
                vec2 nxy = c.rg * 2.0 - 1.0;
                float nz = max(c.b * 2.0 - 1.0, 0.3);
                acc += dot(nxy, nxy) / (nz * nz);
            }
        }
    }
    hTop = mx;
    if (kind == 0) return max(mx - mn, 0.0);
    return sqrt(acc / float(POM_AUTO_GRID * POM_AUTO_GRID));
}

// Depth 0 (top) .. 1 (deepest) at a tile local position.
float pomDepthAt(sampler2D tex, PomTile t, vec2 local) {
    if (t.fromEnc) {
        return 1.0 / (1.0 + exp(clamp(pomHeightFromEnc(tex, t, local) * POM_ENC_GAIN * t.autoGain, -12.0, 12.0)));
    }
    if (t.fromAlbedo) {
        vec2 au = pomTileUvN(t, local);
        vec3 c;
#if POM_SMOOTH
        if (t.smoothTex)
            c = vec3(pomBilinearGather(tex, au, 0, t.edgeW), pomBilinearGather(tex, au, 1, t.edgeW), pomBilinearGather(tex, au, 2, t.edgeW));
        else
#endif
        c = textureLod(tex, au, t.hLod).rgb;
        float l = dot(c, vec3(0.2126, 0.7152, 0.0722));
        return 1.0 / (1.0 + exp(clamp((l - t.lumMean) * POM_ALBEDO_GAIN, -12.0, 12.0)));
    }
    if (!t.fromNormal) {
        vec2 hu = pomTileUvN(t, local);
        float h;
#if POM_SMOOTH
        if (t.smoothTex) h = pomBilinearGather(tex, hu, 0, t.edgeW);
        else
#endif
        h = textureLod(tex, hu, t.hLod).r;
#if POM_HEIGHT_INVERT
        h = 1.0 - h;
#endif
        if (t.autoGain > 1.001) return clamp((t.hTop - h) * t.autoGain, 0.0, 1.0);   // weak heightmap: stretched
        return 1.0 - h;
    }
    // logistic curve: the mean level sits at 0.5, domes rise towards 0 without a flat cut-off
    return 1.0 / (1.0 + exp(clamp(pomHeightFromNormals(tex, t, local) * POM_NORMAL_GAIN * (POM_NORMAL_RADIUS / t.nRadius) * t.autoGain, -12.0, 12.0)));
}

// geoNormal : geometric normal of the face (chunk space, orientation does not matter)
// blockPos  : chunk-local position of the fragment (varying from the vertex shader)
// gradX/Y   : derivatives of the ORIGINAL uv (for the mip level)
// cavity    : out, 1 = nothing, < 1 = occluded (deep texels)
vec2 pomParallax(
    sampler2D matTexture,
    int pbrTextureId,
    vec2 uv,
    vec3 worldPos,
    vec3 blockPos,
    vec3 geoNormal,
    float partialFace,
    vec2 gradX,
    vec2 gradY,
    float noise,
    vec3 lightDirIn,
    out float shadow,
    out float cavity,
    out float dbgSource,
    out vec3 relief
) {
    relief = vec3(0.0);
    cavity = 1.0;
    shadow = 1.0;
    dbgSource = 0.0;

    // derivatives first: they must run in uniform control flow
    vec2 dux = gradX;
    vec2 duy = gradY;
    vec3 dbx = dFdx(blockPos);
    vec3 dby = dFdy(blockPos);

    // stairs, slabs sides, walls, bars...: the face covers only part of a block and its uv does not
    // follow the block grid, so the tile frame is wrong -> no parallax (it showed up as blue lines)
    if (partialFace > 0.001) { dbgSource = 6.0; return uv; }

    // what PBR data does this block have (none at all is fine: the colour texture is the fallback)
    bool hasHeight = false;
    bool hasEnc = false;
    bool hasNormal = false;
    vec2 nScale = vec2(1.0);
    vec2 nBias = vec2(0.0);
    if (pbrTextureId != kInvalidPBRTexture) {
        PBRTextureData d = s_PBRData1._data[pbrTextureId];
        hasHeight = (d.flags & kPBRHasHeightMapTexture) == kPBRHasHeightMapTexture;
        hasEnc = (d.flags & kPBRHasEncNormalTexture) == kPBRHasEncNormalTexture;
        hasNormal = (d.flags & kPBRHasNormalTexture) == kPBRHasNormalTexture;
        nScale = vec2(d.colourToNormalUvScale0, d.colourToNormalUvScale1);
        nBias = vec2(d.colourToNormalUvBias0, d.colourToNormalUvBias1);
    }

    float dist = length(worldPos);
    float fade = 1.0 - smoothstep(POM_FADE_START, POM_FADE_END, dist);
    if (fade <= 0.0) { dbgSource = 6.0; return uv; }

    vec3 V = -worldPos / max(dist, 1e-4);

    // in-plane axes of the face (block aligned), dominant axis of the normal is the plane normal
    vec3 an = abs(geoNormal);
    // only axis aligned faces have a block aligned tile frame (crossed plants, diagonals: skip)
    if (max(an.x, max(an.y, an.z)) < 0.98) { dbgSource = 6.0; return uv; }
    int axN = (an.x > an.y && an.x > an.z) ? 0 : (an.y > an.z ? 1 : 2);
    int axA = axN == 0 ? 1 : 0;
    int axB = axN == 2 ? 1 : 2;
    float vn = abs(V[axN]);
    if (vn < POM_MIN_VN) { dbgSource = 6.0; return uv; }

    // --- which height source? (adaptive) ---
    // A texture in the normal slot that is GREY is a heightmap; a coloured one is an RGB normal map. A flat
    // RGB normal texel is (0.5, 0.5, 1.0), never grey, so one texel is enough to tell them apart.
    bool encOnly = hasEnc && !hasHeight && !hasNormal;   // decided per tile further down (needs the tile frame)
    bool greyTex = false;
    if (!hasHeight && hasNormal) {
        greyTex = pomIsGrey(textureLod(matTexture, uv * nScale + nBias, 0.0).rgb);
    }
    bool fromNormal = hasNormal && !hasHeight && !greyTex;
    bool fromAlbedo = false;
    bool fromEnc = false;
    if (!hasHeight && !greyTex && !fromNormal) {
        if (!encOnly) {
#if POM_ALBEDO_FALLBACK
            fromAlbedo = true;                 // no height data: use the brightness of the colour texture
#else
            return uv;
#endif
        }
    }
#if !POM_NORMAL_ONLY
    if (fromNormal) return uv;
#endif

    // --- tile frame: tile-local = fract(block position); J = d(uv) / d(tile-local) ---
    vec2 local0 = vec2(blockPos[axA], blockPos[axB]);
    vec2 dQx = vec2(dbx[axA], dbx[axB]);
    vec2 dQy = vec2(dby[axA], dby[axB]);
    float det = dQx.x * dQy.y - dQx.y * dQy.x;
    if (!(abs(det) > 1e-12)) { dbgSource = 5.0; return uv; }
    // inverse of Q = [dQx dQy]
    mat2 Qinv = mat2(dQy.y, -dQx.y, -dQy.x, dQx.x) / det;
    mat2 J = mat2(dux, duy) * Qinv;

    // Orientation: each column of J snapped to the atlas axis it points along (the direction of a column is accurate even
    // at grazing angles; its LENGTH is not: J comes from an inverse that is ill conditioned there, which made the tile
    // size breathe from pixel to pixel = the picture swam and lines bent).
    vec2 atlasSize = vec2(textureSize(matTexture, 0));
    vec2 c0 = J[0];
    vec2 c1 = J[1];
    bool c0u = abs(c0.x) > abs(c0.y);
    bool c1u = abs(c1.x) > abs(c1.y);
    if (c0u == c1u) { dbgSource = 5.0; return uv; }      // columns must hit different atlas axes, else the frame is garbage
    // Size: a tile is square in TEXELS, so |d(uv) * atlasSize| = T * |d(block)| for ANY direction on screen. No matrix
    // inverse, weighted by the better conditioned screen axis.
    float lx = length(dQx);
    float ly = length(dQy);
    float wx = lx * lx;
    float wy = ly * ly;
    if (!(wx + wy > 1e-14)) { dbgSource = 5.0; return uv; }
    float Tx = length(dux * atlasSize) / max(lx, 1e-7);
    float Ty = length(duy * atlasSize) / max(ly, 1e-7);
    float T = (Tx * wx + Ty * wy) / (wx + wy);
    if (min(wx, wy) > 0.25 * max(wx, wy) && abs(Tx - Ty) > POM_FRAME_TOLERANCE * T) { dbgSource = 5.0; return uv; }
    // tile sizes are whole texels, almost always powers of two: snap, so the frame is exactly the same in every pixel
    float tP2 = exp2(floor(log2(max(T, 1.0)) + 0.5));
    T = abs(T - tP2) < 0.12 * tP2 ? tP2 : floor(T + 0.5);
    c0 = c0u ? vec2(sign(c0.x) * T / atlasSize.x, 0.0) : vec2(0.0, sign(c0.y) * T / atlasSize.y);
    c1 = c1u ? vec2(sign(c1.x) * T / atlasSize.x, 0.0) : vec2(0.0, sign(c1.y) * T / atlasSize.y);
    J = mat2(c0, c1);

    vec2 localF = local0 - floor(local0);          // 0..1 inside the block face
    PomTile tile;
    tile.J = J;
    tile.origin = uv - J * localF;
    {
        // tile corners lie on whole texels: remove what is left of the derivative noise (only when it is close to a corner)
        vec2 oT = tile.origin * atlasSize;
        vec2 oR = floor(oT + 0.5);
        if (all(lessThan(abs(oT - oR), vec2(0.2)))) tile.origin = oR / atlasSize;
    }
    tile.Rinv = inverse(J) * mat2(1.0 / atlasSize.x, 0.0, 0.0, 1.0 / atlasSize.y);   // texel direction -> tile-local (normalised where used)
    tile.tilePx = vec2(T);
    if (tile.tilePx.x < 4.0 || tile.tilePx.x > 4096.0) { dbgSource = 5.0; return uv; }
    tile.nScale = nScale;
    tile.nBias = nBias;
    tile.nOrigin = tile.origin * nScale + nBias;
    tile.nJ = mat2(J[0] * nScale, J[1] * nScale);
    tile.nRadius = max(POM_NORMAL_RADIUS, POM_NORMAL_MIN_RADIUS_TEXELS / tile.tilePx.x);
    tile.fromNormal = fromNormal;
    tile.fromAlbedo = fromAlbedo;
    tile.fromEnc = false;
    tile.autoGain = 1.0;
    tile.hTop = 1.0;
    {
        float tpp = max(length(dux * atlasSize), length(duy * atlasSize));   // texels per screen pixel
        tile.edgeW = mix(0.5, clamp(0.5 * tpp, POM_EDGE_MIN, 0.5), POM_PIXEL_SHARP);
    }
    tile.texSize = atlasSize;
    {
        vec2 e0 = tile.nOrigin * atlasSize;
        vec2 e1 = (tile.nOrigin + tile.nJ * vec2(1.0)) * atlasSize;
        tile.encMin = ivec2(floor(min(e0, e1) + 0.5));
        tile.encSize = max(ivec2(floor(abs(e1 - e0) + 0.5)), ivec2(1));
    }
    if (encOnly) {
        // A texture in the normal slot that is a plain heightmap has grey texels with alpha 1; edge encoded
        // normals have 0.5 in every channel (alpha included) on flat texels. Look at the middle of the tile.
        vec4 cc = pomFetchEnc(matTexture, tile, tile.encSize / 2);
        bool heightTile = pomIsGrey(cc.rgb) && cc.a > 0.85;
        if (heightTile) {
            // plain heightmap in the normal slot: height = .r (the normal slot is read by pomDepthAt)
        } else {
#if POM_ENC_HEIGHT
            tile.fromEnc = true;
#else
#if POM_ALBEDO_FALLBACK
            fromAlbedo = true;
            tile.fromAlbedo = true;
            tile.fromEnc = false;
#else
            return uv;   // fix 189: tidak ada heightmap asli -> tanpa POM
#endif
#endif
        }
    }
    fromEnc = tile.fromEnc;
    dbgSource = fromEnc ? 3.0 : (fromNormal ? 2.0 : (fromAlbedo ? 4.0 : 1.0));
#if POM_AUTO
    if (!fromAlbedo && tile.tilePx.x <= POM_AUTO_MAX_PX) {
        int kind = fromEnc ? 1 : (fromNormal ? 2 : 0);
        float hTop;
        float amp = pomProbe(matTexture, tile, kind, hTop);
        float emptyBelow = kind == 0 ? POM_AUTO_EMPTY_HEIGHT : (kind == 1 ? POM_AUTO_EMPTY_ENC : POM_AUTO_EMPTY_NORMAL);
        float target = kind == 0 ? POM_AUTO_HEIGHT_TARGET : (kind == 1 ? POM_AUTO_ENC_TARGET : POM_AUTO_NORMAL_TARGET);
        if (amp < emptyBelow) {
#if POM_ALBEDO_FALLBACK
            // nothing in the data of this tile: the brightness of the colour texture is the only relief there is
            fromAlbedo = true;
            fromEnc = false;
            fromNormal = false;
            tile.fromAlbedo = true;
            tile.fromEnc = false;
            tile.fromNormal = false;
            dbgSource = 7.0;
#endif
        } else if (amp < target) {
            tile.autoGain = clamp(target / amp, 1.0, POM_AUTO_MAX_GAIN);
            tile.hTop = hTop;
        }
    }
#endif
    tile.lumMean = tile.fromAlbedo
        ? dot(textureLod(matTexture, tile.origin + J * vec2(0.5), log2(max(tile.tilePx.x, 1.0))).rgb,
            vec3(0.2126, 0.7152, 0.0722))
        : 0.5;
    // keep bilinear / mip footprints inside the tile
    float lod = max(log2(max(max(length(dux), length(duy)) * max(atlasSize.x, atlasSize.y), 1e-4)), 0.0);
    tile.hLod = clamp(log2(tile.tilePx.x / 32.0), 0.0, 2.0) * POM_HIRES_BLUR;
    // slope taps are spaced RADIUS / SAMPLES apart (in texels): filter about that wide, never into noise
    tile.nLod = clamp(log2(max(tile.nRadius * tile.tilePx.x / float(POM_NORMAL_SAMPLES), 1.0)) - 1.0, 0.0, 3.0);
    tile.smoothTex = POM_SMOOTH != 0 && tile.tilePx.x <= POM_SMOOTH_MAX_PX;
    tile.smoothNormal = POM_SMOOTH_NORMAL != 0 && tile.smoothTex && tile.nLod < 0.5;
    float insetPx = min(0.5 * exp2(max(lod, max(tile.hLod, tile.nLod))), 0.25 * tile.tilePx.x);
    tile.inset = insetPx / tile.tilePx.x;

    // --- ray: total shift (tile units) between the top and the bottom of the surface ---
    // The eye ray moves along -V; in tile-local axes the in-plane part is -V_plane / vn per block.
    vec2 shiftDir = -vec2(V[axA], V[axB]) / vn;
    float lowRes = mix(POM_LOWRES_DEPTH_MUL, 1.0, smoothstep(16.0, POM_LOWRES_PX_FULL, tile.tilePx.x));
    lowRes *= 1.0 + 0.5 * clamp((16.0 - tile.tilePx.x) / 8.0, 0.0, 1.0);   // 8x and below: a bit deeper still
    float depthScale = POM_DEPTH * fade * lowRes
        * (fromNormal ? POM_NORMAL_ONLY_DEPTH : 1.0) * (fromAlbedo ? POM_ALBEDO_DEPTH : 1.0)
        * (fromEnc ? POM_ENC_DEPTH : 1.0);
    depthScale *= smoothstep(POM_MIN_VN, POM_GRAZE_VN, vn);
    vec2 dTot = shiftDir * depthScale;
    float len = length(dTot);
    if (len > POM_MAX_SHIFT) dTot *= POM_MAX_SHIFT / len;   // scale, do not clamp: no smearing

    // --- outward relief ---
    // The same search as for a sunken surface, only the ray starts one full shift earlier: it enters the volume at the top of the relief,
    // which stands POM_DEPTH blocks OUT of the face, and goes down to the face. depth 0 (white) = highest point, depth 1 = on the face.
    // A ray that finds nothing ends on the face itself (hit depth 1 -> local + dTot * 1 = the original point).
    localF -= dTot * POM_OUTWARD;

    // --- linear search along the ray ---
    // layers follow the shift in texels, so hi-res textures get enough of them (few layers = needles)
    float shiftPx = length(dTot) * tile.tilePx.x;
    int maxSteps = fromNormal ? POM_NORMAL_MAX_STEPS : (fromEnc ? POM_ENC_MAX_STEPS : POM_MAX_STEPS);
    // low-res tiles: a layer never moves more than one texel (1-texel features of pixel art must not be skipped);
    // fewer layers with distance, the binary search below makes the hit exact anyway
    float spt = tile.tilePx.x <= 32.0 ? 0.67 : POM_STEPS_PER_TEXEL;
    float distK = 1.0 - 0.25 * smoothstep(8.0, POM_FADE_END, dist);
    int steps = int(clamp((shiftPx * spt + 0.5) * distK, float(POM_MIN_STEPS), float(maxSteps)));
    float layer = 1.0 / float(steps);
    float rayD = noise * layer;                    // 0 unless POM_TAA_JITTER
    float surf = pomDepthAt(matTexture, tile, localF + dTot * rayD);
    float prevD = rayD;
    float prevSurf = surf;
    for (int i = 0; i < POM_MAX_STEPS; i++) {
        if (i >= steps || rayD >= surf) break;
        prevD = rayD;
        prevSurf = surf;
        rayD += layer;
        surf = pomDepthAt(matTexture, tile, localF + dTot * rayD);
    }

    // --- binary search between the last point above and the first point below the surface ---
    float hiD = rayD;
    float hiSurf = surf;
    if (rayD >= surf) {
        float loD = prevD;
        for (int j = 0; j < POM_REFINE_STEPS; j++) {
            float mid = 0.5 * (loD + hiD);
            float s = pomDepthAt(matTexture, tile, localF + dTot * mid);
            if (mid >= s) { hiD = mid; hiSurf = s; }
            else loD = mid;
        }
    } else {
        hiD = 1.0;                                 // ray never went below the surface
        hiSurf = surf;
    }

    // normalised depth of the hit (0 = top, 1 = deepest possible)
    float hitDepth = clamp(hiSurf, 0.0, 1.0);
    // normal-only textures: the mean level is at 0.5, only what lies below it is a crevice
    float occl = (fromNormal || fromEnc) ? clamp((hitDepth - 0.30) / 0.60, 0.0, 1.0)
        : (fromAlbedo ? clamp((hitDepth - 0.50) / 0.50, 0.0, 1.0) : hitDepth);
    cavity = mix(1.0, 1.0 - POM_AO * smoothstep(0.0, 1.0, occl), fade);
#if POM_DEBUG_HEIGHT
    cavity = 1.0 - hitDepth;
#endif

#if POM_SHADOW
    // --- self shadow: from the hit point towards the light, inside the same height field ---
    // lightDirIn only has to be the light axis: its sign is not relied on (the light that is up has y > 0).
    {
        float lenL = length(lightDirIn);
        if (lenL > 0.5) {
            vec3 L = lightDirIn / lenL;
            if (L.y < 0.0) L = -L;
            float ln = L[axN] * (V[axN] >= 0.0 ? 1.0 : -1.0);        // light . outward face normal
            float lightUp = smoothstep(0.03, 0.15, L.y);
            if (ln > 0.03 && lightUp > 0.0 && hiD > 0.02) {
                float hHit = hiD * depthScale;                         // blocks below the top plane
                vec2 dL = vec2(L[axA], L[axB]) / max(ln, 0.15) * hHit; // tile shift until the ray leaves the top
                float lL = length(dL);
                if (lL > POM_MAX_SHIFT) dL *= POM_MAX_SHIFT / lL;
                vec2 pHit = localF + dTot * hiD;
                int nSh = fromNormal ? POM_SHADOW_STEPS_NORMAL : (fromEnc ? POM_ENC_SHADOW_STEPS : POM_SHADOW_STEPS);
                float occ = 0.0;
                for (int i = 1; i <= POM_SHADOW_STEPS; i++) {
                    if (i > nSh || occ >= 1.0) break;
                    float t = float(i) / float(nSh);
                    float dRay = hiD * (1.0 - t);                      // depth of the ray at this step
                    float surfL = pomDepthAt(matTexture, tile, pHit + dL * t);
                    // surface above the ray = occluder; occluders near the shaded point count more
                    occ = max(occ, (dRay - surfL) * (1.0 - t) * POM_SHADOW_SOFT);
                }
                shadow = 1.0 - clamp(occ, 0.0, 1.0) * lightUp * fade * POM_SHADOW_STRENGTH;
            }
        }
    }
#endif

#if POM_RELIEF
    if (tile.tilePx.x <= POM_RELIEF_MAX_PX) {
        float rw = fromAlbedo ? 1.0 : (fromEnc ? POM_RELIEF_ENC : POM_RELIEF_OTHER);
        vec2 pH = localF + dTot * hiD;
        float e = 0.5 / tile.tilePx.x;
        float gA = pomDepthAt(matTexture, tile, pH + vec2(e, 0.0)) - pomDepthAt(matTexture, tile, pH - vec2(e, 0.0));
        float gB = pomDepthAt(matTexture, tile, pH + vec2(0.0, e)) - pomDepthAt(matTexture, tile, pH - vec2(0.0, e));
        // surface z = -depthScale * depth, so the normal leans towards where the depth grows (slope in blocks per block)
        vec2 g = clamp(vec2(gA, gB) * (depthScale / (2.0 * e)), vec2(-1.5), vec2(1.5));
        vec3 eA = vec3(float(axA == 0), float(axA == 1), float(axA == 2));
        vec3 eB = vec3(float(axB == 0), float(axB == 1), float(axB == 2));
        relief = (eA * g.x + eB * g.y) * (POM_RELIEF_STRENGTH * rw * fade);
    }
#endif

    return pomTileUv(tile, localF + dTot * hiD);
}

#endif

#if defined(MATERIAL_ACTOR_FORWARD_PBR) \
    || defined(MATERIAL_ACTOR_GLINT_FORWARD_PBR) \
    || defined(MATERIAL_ACTOR_MULTI_TEXTURE_FORWARD_PBR) \
    || defined(MATERIAL_ACTOR_PATTERN_FORWARD_PBR) \
    || defined(MATERIAL_ACTOR_PATTERN_GLINT_FORWARD_PBR) \
    || defined(MATERIAL_ACTOR_TINT_FORWARD_PBR) \
    || defined(MATERIAL_ACTOR_PREPASS) \
    || defined(MATERIAL_ACTOR_GLINT_PREPASS) \
    || defined(MATERIAL_ACTOR_MULTI_TEXTURE_PREPASS) \
    || defined(MATERIAL_ACTOR_PATTERN_PREPASS) \
    || defined(MATERIAL_ACTOR_PATTERN_GLINT_PREPASS) \
    || defined(MATERIAL_ACTOR_TINT_PREPASS)

uniform vec4 PBRTextureFlags;
uniform vec4 MetalnessUniform;
uniform vec4 EmissiveUniform;
uniform vec4 RoughnessUniform;
uniform vec4 SubsurfaceUniform;

SAMPLER2D(s_MERSTexture);
SAMPLER2D(s_NormalTexture);

void texturePBRMaterials(
    vec2 uv,
    vec3 tangent,
    vec3 bitangent,
    inout vec3 normal,
    inout vec4 mers
) {
    mers = vec4(MetalnessUniform.r, EmissiveUniform.r, RoughnessUniform.r, SubsurfaceUniform.r);

    int pbrTextureFlags = int(PBRTextureFlags.r);

    if ((pbrTextureFlags & kPBRHasMaterialTexture) == kPBRHasMaterialTexture) {
        vec4 mersTex = texture(s_MERSTexture, uv);
        mers.rgb = mersTex.rgb;
        if ((pbrTextureFlags & kPBRHasSubsurfaceChannel) == kPBRHasSubsurfaceChannel)
            mers.a = mersTex.a;
    }

    bool hasNormalTex = (pbrTextureFlags & kPBRHasNormalTexture) == kPBRHasNormalTexture;
    bool hasHeightmapTex = (pbrTextureFlags & kPBRHasHeightMapTexture) == kPBRHasHeightMapTexture;
    bool hasEncNormalTex = (pbrTextureFlags & kPBRHasEncNormalTexture) == kPBRHasEncNormalTexture;

    vec3 tNormal = vec3(0.0, 0.0, 1.0);

    if (hasNormalTex) {
        tNormal = texture(s_NormalTexture, uv).rgb * 2.0 - 1.0;
    } else if (hasHeightmapTex) {
        tNormal = calcNormalFromHeightmap(s_NormalTexture, uv);
    } else if (hasEncNormalTex) {
        vec4 normalTex = textureLod(s_NormalTexture, uv, 0.0);
        tNormal = calcNormalFromEncTexture(s_NormalTexture, normalTex, uv);
    }

    if (hasNormalTex || hasHeightmapTex || hasEncNormalTex) {
        tNormal.xy *= NORMAL_STRENGTH;
        tNormal = normalize(tNormal);
        mat3 tbn = mat3(normalize(tangent), normalize(bitangent), normal);
        normal = tbn * tNormal;
    }
}

#endif

#if defined(MATERIAL_ACTOR_BANNER_FORWARD_PBR) \
    || defined(MATERIAL_ACTOR_BANNER_PREPASS)

uniform vec4 BannerBasePBRTextureData[4];

void texturePBRMaterials(
    sampler2D matTexture,
    vec2 uv,
    vec3 tangent,
    vec3 bitangent,
    inout vec3 normal,
    inout vec4 mers
) {
    int pbrTextureFlags = int(BannerBasePBRTextureData[2].r);

    mers = vec4(BannerBasePBRTextureData[2].abg, BannerBasePBRTextureData[3].r);

    vec2 materialUVScale = vec2(BannerBasePBRTextureData[0].x, BannerBasePBRTextureData[0].y);
    vec2 materialUVBias = vec2(BannerBasePBRTextureData[0].z, BannerBasePBRTextureData[0].w);

    if ((pbrTextureFlags & kPBRHasMaterialTexture) == kPBRHasMaterialTexture) {
        vec4 mersTex = texture(matTexture, uv * materialUVScale + materialUVBias);
        mers.rgb = mersTex.rgb;
        if ((pbrTextureFlags & kPBRHasSubsurfaceChannel) == kPBRHasSubsurfaceChannel)
            mers.a = mersTex.a;
    }

    vec2 normalUVScale = vec2(BannerBasePBRTextureData[1].x, BannerBasePBRTextureData[1].y);
    vec2 normalUVBias = vec2(BannerBasePBRTextureData[1].z, BannerBasePBRTextureData[1].w);
    vec2 normalUV = uv * normalUVScale + normalUVBias;

    float mipFade = clamp(2.0 - min(
        BannerBasePBRTextureData[3].w - BannerBasePBRTextureData[3].y,
        BannerBasePBRTextureData[3].w
    ), 0.0, 1.0);

    bool hasNormalTex = (pbrTextureFlags & kPBRHasNormalTexture) == kPBRHasNormalTexture;
    bool hasHeightmapTex = (pbrTextureFlags & kPBRHasHeightMapTexture) == kPBRHasHeightMapTexture;
    bool hasEncNormalTex = (pbrTextureFlags & kPBRHasEncNormalTexture) == kPBRHasEncNormalTexture;

    vec3 tNormal = vec3(0.0, 0.0, 1.0);

    if (hasNormalTex) {
        tNormal = texture(matTexture, normalUV).rgb * 2.0 - 1.0;
    } else if (hasHeightmapTex) {
        tNormal = calcNormalFromHeightmap(matTexture, normalUV);
        tNormal.xy *= mipFade;
    } else if (hasEncNormalTex) {
        vec4 normalTex = textureLod(matTexture, normalUV, 0.0);
        if (normalTex.r == normalTex.g && normalTex.g == normalTex.b)
            tNormal = calcNormalFromHeightmap(matTexture, normalUV);
        else
            tNormal = calcNormalFromEncTexture(matTexture, normalTex, normalUV);
        tNormal.xy *= mipFade;
    }

    if (hasNormalTex || hasHeightmapTex || hasEncNormalTex) {
        tNormal.xy *= NORMAL_STRENGTH;
        tNormal = normalize(tNormal);
        mat3 tbn = mat3(normalize(tangent), normalize(bitangent), normal);
        normal = tbn * tNormal;
    }
}

#endif
#endif
