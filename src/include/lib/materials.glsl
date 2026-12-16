#ifndef MATERIALS_INCLUDED
#define MATERIALS_INCLUDED

#ifndef NORMAL_STRENGTH
#define NORMAL_STRENGTH 1.25
#endif

// ---- Parallax occlusion mapping (terrain prepass, textures that have a heightmap) ----------
#ifndef POM_ENABLED
#define POM_ENABLED 1
#endif
#define POM_DEPTH 0.10          // depth of the surface in blocks (1.0 = a full block)
#define POM_MIN_STEPS 8         // ray-march layers when looking straight at the face
#define POM_MAX_STEPS 40        // ray-march layers at grazing angles
#define POM_STEPS_PER_TEXEL 0.7 // layers per texel of parallax shift (more shift in texels = more layers)
#define POM_HIRES_BLUR 0.75     // blur of the height lookups on 64x+ textures (mip bias per doubling above 32px)
#define POM_REFINE_STEPS 5      // binary search steps after the linear search (exact hit, no banding)
#define POM_FADE_START 14.0     // blocks: full effect up to here
#define POM_FADE_END 26.0       // blocks: off beyond here
#define POM_MAX_SHIFT 0.30      // max parallax shift in tiles; the depth is scaled down at grazing angles
#define POM_MIN_VN 0.10         // no parallax below this cos(view, normal)
#define POM_AO 0.60             // ambient occlusion from the depth of the hit (0 = off)
#define POM_ALBEDO_DARKEN 0.25  // extra albedo darkening in deep texels
#define POM_TAA_JITTER 0        // 1 = per pixel noise on the ray start (not needed with the refine steps)
#define POM_NORMAL_ONLY 1       // 1 = also fake depth for textures that only have an RGB normal map
#define POM_NORMAL_ONLY_DEPTH 0.55 // depth multiplier for those textures (derived height is less reliable)
#define POM_NORMAL_GAIN 2.2     // slope -> depth gain for RGB normal maps (soft saturation)
#define POM_NORMAL_FLIP_Y 0     // 1 if grooves of RGB normal maps look raised instead of sunken
#define POM_HEIGHT_INVERT 0     // 1 if your heightmaps are black = high
#define POM_DEBUG_TILE 0        // 1 = show fract(block position) as colour, to check the tile frame

const int kInvalidPBRTexture       = 0xFFFF;
const int kPBRHasMaterialTexture   = 1;
const int kPBRHasSubsurfaceChannel = 2;
const int kPBRHasNormalTexture     = 4;
const int kPBRHasHeightMapTexture  = 8;
const int kPBRHasEncNormalTexture  = 16;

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
    return clamp(255.0 / 127.0 * (metalnessSubsurface - 128.0 / 255.0), 0.0, 1.0);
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
        tNormal = textureGrad(matTexture, normalUV, gradX * normalUVScale,
            gradY * normalUVScale).rgb * 2.0 - 1.0;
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
    float nRadius;   // kernel radius in texels for heights derived from RGB normals
    vec2 nScale;
    vec2 nBias;
    bool fromNormal;
};

vec2 pomTileUv(PomTile t, vec2 local) {
    vec2 l = fract(local);
    l = clamp(l, vec2(t.inset), vec2(1.0 - t.inset));
    return t.origin + t.J * l;
}

// Depth 0 (top) .. 1 (deepest) at a tile local position.
float pomDepthAt(sampler2D tex, PomTile t, vec2 local) {
    if (!t.fromNormal) {
        float h = textureLod(tex, pomTileUv(t, local) * t.nScale + t.nBias, t.hLod).r;
#if POM_HEIGHT_INVERT
        h = 1.0 - h;
#endif
        return 1.0 - h;
    }
    // RGB normal map: the slopes around the texel point towards it when it is a groove.
    // Wide bilinear taps (1.5 texel) low-pass the result so single pebbles do not become needles.
    float rel = 0.0;
    vec2 step1 = vec2(t.nRadius) / t.tilePx;
    for (int k = 0; k < 4; k++) {
        vec2 dir = k == 0 ? vec2(1.0, 0.0) : k == 1 ? vec2(-1.0, 0.0)
            : k == 2 ? vec2(0.0, 1.0) : vec2(0.0, -1.0);
        vec3 n = textureLod(tex, pomTileUv(t, local + dir * step1) * t.nScale + t.nBias, t.hLod).rgb
            * 2.0 - 1.0;
#if POM_NORMAL_FLIP_Y
        n.y = -n.y;
#endif
        rel += dot(n.xy / max(n.z, 0.35), dir);
    }
    return (1.0 - exp(-max(rel, 0.0) * 0.25 * POM_NORMAL_GAIN)) * POM_NORMAL_ONLY_DEPTH;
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
    out float cavity
) {
    cavity = 1.0;

    // derivatives first: they must run in uniform control flow
    vec2 dux = gradX;
    vec2 duy = gradY;
    vec3 dbx = dFdx(blockPos);
    vec3 dby = dFdy(blockPos);

    if (pbrTextureId == kInvalidPBRTexture) return uv;
    // stairs, slabs sides, walls, bars...: the face covers only part of a block and its uv does not
    // follow the block grid, so the tile frame is wrong -> no parallax (it showed up as blue lines)
    if (partialFace > 0.001) return uv;

    PBRTextureData d = s_PBRData1._data[pbrTextureId];
    bool hasHeight = (d.flags & kPBRHasHeightMapTexture) == kPBRHasHeightMapTexture;
    bool hasEnc = (d.flags & kPBRHasEncNormalTexture) == kPBRHasEncNormalTexture;
    bool hasNormal = (d.flags & kPBRHasNormalTexture) == kPBRHasNormalTexture;
    if (!hasHeight && !hasEnc && !hasNormal) return uv;
    bool fromNormal = hasNormal && !hasHeight;
#if !POM_NORMAL_ONLY
    if (fromNormal) return uv;
#endif

    float dist = length(worldPos);
    float fade = 1.0 - smoothstep(POM_FADE_START, POM_FADE_END, dist);
    if (fade <= 0.0) return uv;

    vec3 V = -worldPos / max(dist, 1e-4);

    // in-plane axes of the face (block aligned), dominant axis of the normal is the plane normal
    vec3 an = abs(geoNormal);
    // only axis aligned faces have a block aligned tile frame (crossed plants, diagonals: skip)
    if (max(an.x, max(an.y, an.z)) < 0.98) return uv;
    int axN = (an.x > an.y && an.x > an.z) ? 0 : (an.y > an.z ? 1 : 2);
    int axA = axN == 0 ? 1 : 0;
    int axB = axN == 2 ? 1 : 2;
    float vn = abs(V[axN]);
    if (vn < POM_MIN_VN) return uv;

    vec2 nScale = vec2(d.colourToNormalUvScale0, d.colourToNormalUvScale1);
    vec2 nBias = vec2(d.colourToNormalUvBias0, d.colourToNormalUvBias1);

    // an encoded normal texture is only a heightmap where it is grey
    if (!hasHeight && !fromNormal) {
        vec4 t = textureLod(matTexture, uv * nScale + nBias, 0.0);
        if (!(t.r == t.g && t.g == t.b)) return uv;
    }

    // --- tile frame: tile-local = fract(block position); J = d(uv) / d(tile-local) ---
    vec2 local0 = vec2(blockPos[axA], blockPos[axB]);
    vec2 dQx = vec2(dbx[axA], dbx[axB]);
    vec2 dQy = vec2(dby[axA], dby[axB]);
    float det = dQx.x * dQy.y - dQx.y * dQy.x;
    if (!(abs(det) > 1e-12)) return uv;
    // inverse of Q = [dQx dQy]
    mat2 Qinv = mat2(dQy.y, -dQx.y, -dQy.x, dQx.x) / det;
    mat2 J = mat2(dux, duy) * Qinv;

    // snap to an axis-aligned +-S matrix (tiles are never skewed): removes derivative noise
    float S = 0.5 * (length(J[0]) + length(J[1]));
    if (!(S > 1e-8)) return uv;
    if (abs(length(J[0]) - length(J[1])) > 0.2 * S) return uv;
    vec2 c0 = J[0];
    vec2 c1 = J[1];
    c0 = abs(c0.x) > abs(c0.y) ? vec2(sign(c0.x) * S, 0.0) : vec2(0.0, sign(c0.y) * S);
    c1 = abs(c1.x) > abs(c1.y) ? vec2(sign(c1.x) * S, 0.0) : vec2(0.0, sign(c1.y) * S);
    // columns must be perpendicular, equally long and a plausible tile size, else the frame is garbage
    if (abs(dot(c0, c1)) > 1e-12) return uv;
    J = mat2(c0, c1);

    vec2 atlasSize = vec2(textureSize(matTexture, 0));
    vec2 localF = local0 - floor(local0);          // 0..1 inside the block face
    PomTile tile;
    tile.J = J;
    tile.origin = uv - J * localF;
    tile.tilePx = vec2(S) * atlasSize;
    if (tile.tilePx.x < 4.0 || tile.tilePx.x > 4096.0) return uv;
    tile.nScale = nScale;
    tile.nBias = nBias;
    tile.fromNormal = fromNormal;
    // keep bilinear / mip footprints inside the tile
    float lod = max(log2(max(max(length(dux), length(duy)) * max(atlasSize.x, atlasSize.y), 1e-4)), 0.0);
    tile.hLod = clamp(log2(tile.tilePx.x / 32.0), 0.0, 2.0) * POM_HIRES_BLUR;
    tile.nRadius = clamp(1.5 * tile.tilePx.x / 32.0, 1.5, 6.0);
    float insetPx = min(0.5 * exp2(max(lod, tile.hLod)), 0.25 * tile.tilePx.x);
    tile.inset = insetPx / tile.tilePx.x;

    // --- ray: total shift (tile units) between the top and the bottom of the surface ---
    // The eye ray moves along -V; in tile-local axes the in-plane part is -V_plane / vn per block.
    vec2 shiftDir = -vec2(V[axA], V[axB]) / vn;
    float depthScale = POM_DEPTH * fade;
    vec2 dTot = shiftDir * depthScale;
    float len = length(dTot);
    if (len > POM_MAX_SHIFT) dTot *= POM_MAX_SHIFT / len;   // scale, do not clamp: no smearing

    // --- linear search along the ray ---
    // layers follow the shift in texels, so hi-res textures get enough of them (few layers = needles)
    float shiftPx = length(dTot) * tile.tilePx.x;
    int steps = int(clamp(shiftPx * POM_STEPS_PER_TEXEL + 0.5, float(POM_MIN_STEPS), float(POM_MAX_STEPS)));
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
    if (fromNormal) hitDepth /= max(POM_NORMAL_ONLY_DEPTH, 1e-3);
    float occl = clamp(hitDepth, 0.0, 1.0);
    cavity = mix(1.0, 1.0 - POM_AO * smoothstep(0.0, 1.0, occl), fade);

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
