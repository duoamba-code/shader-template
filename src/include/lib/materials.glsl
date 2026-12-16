#ifndef MATERIALS_INCLUDED
#define MATERIALS_INCLUDED

#ifndef NORMAL_STRENGTH
#define NORMAL_STRENGTH 1.25
#endif

// ---- Parallax occlusion mapping (terrain prepass, textures that have a heightmap) ----------
#ifndef POM_ENABLED
#define POM_ENABLED 1
#endif
#define POM_DEPTH 0.25          // depth of the surface in blocks (1.0 = a full block)
#define POM_STEPS 24            // ray-march layers (cost). TAA hides the rest, see POM_TAA_JITTER
#define POM_FADE_START 24.0     // blocks: full effect up to here
#define POM_FADE_END 40.0       // blocks: off beyond here
#define POM_MAX_SHIFT 1.0       // max parallax shift in tiles (limits grazing angle stretching)
#define POM_CAVITY 0.55         // darkening of deep texels (adds to the sense of depth)
#define POM_TAA_JITTER 1        // 1 = per pixel, per frame start offset; the engine TAA averages it
#define POM_NORMAL_DEPTH_SCALE 1.4 // depth derived from RGB normal maps (higher = deeper)
#define POM_NORMAL_FLIP_Y 0     // 1 if horizontal grooves look raised instead of sunken
#define POM_HEIGHT_INVERT 0     // 1 if your heightmaps are black = high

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
// Parallax occlusion mapping
//
// Ray-marches the heightmap (white = top of the surface, black = POM_DEPTH blocks deep) along the
// view ray and returns the colour-atlas uv where the ray hits. Use that uv for the albedo, MER and
// normal lookups. Must run in uniform control flow (uses derivatives).
//
//  * Tileable: the atlas tile of the face is found from the derivatives (one face = one block =
//    one tile, resolution detected per fragment), the ray is marched in tile local coordinates and
//    wrapped with fract(), so it never leaves into a neighbouring atlas tile. This assumes the
//    atlas tiles sit on a grid of their own size.
//  * Cotangent frame from the uv derivatives: no dependence on the engine's tangent conventions.
//  * TAA: the ray start is offset by interleaved gradient noise that changes every frame
//    (seeded from the TAA sub pixel jitter), so POM_STEPS can stay low; the engine's TAA averages
//    the layer banding away.
//  * Textures that only have an RGB normal map (no heightmap) are left untouched.
//
// geoNormal : any normal of the face (orientation does not matter)
// cavity    : out, 1 = nothing, < 1 darkens deep texels
// ---------------------------------------------------------------------------------------------
float pomNoise(vec2 fragCoord, vec4 subPixelOffset) {
    float frame = 0.0;
#if POM_TAA_JITTER
    frame = fract(subPixelOffset.x * 4096.0 + subPixelOffset.y * 2731.0) * 64.0;
#endif
    vec2 p = fragCoord + frame * 5.588238;
    return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715))));
}

float pomHeightAt(sampler2D tex, vec2 colourUv, vec2 nScale, vec2 nBias) {
    float h = textureLod(tex, colourUv * nScale + nBias, 0.0).r;
#if POM_HEIGHT_INVERT
    h = 1.0 - h;
#endif
    return h;
}

// Depth 0 (top) .. 1 (deepest) at a tile local position.
// Heightmap textures read it directly. RGB normal maps have no height, so it is derived from the
// slopes around the texel: where the neighbouring normals lean towards it, it is a groove.
float pomDepthAt(sampler2D tex, vec2 local, vec2 originUv, vec2 tilePx, vec2 tileUv,
    vec2 nScale, vec2 nBias, bool fromNormal) {
    vec2 halfTexel = 0.5 / tilePx;
    if (!fromNormal) {
        vec2 p = originUv + clamp(fract(local), halfTexel, 1.0 - halfTexel) * tileUv;
        return 1.0 - pomHeightAt(tex, p, nScale, nBias);
    }
    float rel = 0.0;
    for (int k = 0; k < 4; k++) {
        vec2 dir = k == 0 ? vec2(1.0, 0.0) : k == 1 ? vec2(-1.0, 0.0)
            : k == 2 ? vec2(0.0, 1.0) : vec2(0.0, -1.0);
        vec2 q = clamp(fract(local + dir * 1.5 / tilePx), halfTexel, 1.0 - halfTexel);
        vec3 n = textureLod(tex, (originUv + q * tileUv) * nScale + nBias, 0.0).rgb * 2.0 - 1.0;
#if POM_NORMAL_FLIP_Y
        n.y = -n.y;
#endif
        rel += dot(n.xy / max(n.z, 0.35), dir);
    }
    return clamp(-rel * POM_NORMAL_DEPTH_SCALE, 0.0, 1.0);
}

vec2 pomParallax(
    sampler2D matTexture,
    int pbrTextureId,
    vec2 uv,
    vec3 worldPos,
    vec3 geoNormal,
    float noise,
    out float cavity
) {
    cavity = 1.0;
    if (pbrTextureId == kInvalidPBRTexture) return uv;

    PBRTextureData d = s_PBRData1._data[pbrTextureId];
    bool hasHeight = (d.flags & kPBRHasHeightMapTexture) == kPBRHasHeightMapTexture;
    bool hasEnc = (d.flags & kPBRHasEncNormalTexture) == kPBRHasEncNormalTexture;
    bool hasNormal = (d.flags & kPBRHasNormalTexture) == kPBRHasNormalTexture;
    if (!hasHeight && !hasEnc && !hasNormal) return uv;
    bool fromNormal = hasNormal && !hasHeight;

    float dist = length(worldPos);
    float fade = 1.0 - smoothstep(POM_FADE_START, POM_FADE_END, dist);
    if (fade <= 0.0) return uv;

    vec3 V = -worldPos / max(dist, 1e-4);
    vec3 N = normalize(geoNormal);
    if (dot(N, V) < 0.0) N = -N;
    float vn = dot(N, V);
    if (vn < 0.04) return uv;

    vec2 nScale = vec2(d.colourToNormalUvScale0, d.colourToNormalUvScale1);
    vec2 nBias = vec2(d.colourToNormalUvBias0, d.colourToNormalUvBias1);

    // an encoded normal texture is only a heightmap where it is grey
    if (!hasHeight && !fromNormal) {
        vec4 t = textureLod(matTexture, uv * nScale + nBias, 0.0);
        if (!(t.r == t.g && t.g == t.b)) return uv;
    }

    // --- surface frame from derivatives ---
    vec3 dpx = dFdx(worldPos);
    vec3 dpy = dFdy(worldPos);
    vec2 dux = dFdx(uv);
    vec2 duy = dFdy(uv);

    vec3 dp2perp = cross(dpy, N);
    vec3 dp1perp = cross(N, dpx);
    vec3 T = dp2perp * dux.x + dp1perp * duy.x;   // direction of +u
    vec3 B = dp2perp * dux.y + dp1perp * duy.y;   // direction of +v
    float tl = length(T);
    float bl = length(B);
    if (!(tl > 1e-12) || !(bl > 1e-12)) return uv;
    T /= tl;
    B /= bl;

    // uv per block (one block = one tile) and the atlas tile of this fragment
    float uvPerBlock = sqrt((dot(dux, dux) + dot(duy, duy))
        / max(dot(dpx, dpx) + dot(dpy, dpy), 1e-12));
    vec2 atlasSize = vec2(textureSize(matTexture, 0));
    vec2 tilePx = exp2(floor(log2(max(vec2(uvPerBlock) * atlasSize, vec2(1.0))) + 0.5));
    vec2 uvPx = uv * atlasSize;
    vec2 originPx = floor((uvPx + 1e-3) / tilePx) * tilePx;
    vec2 local0 = (uvPx - originPx) / tilePx;

    // --- ray: total shift (tile units) between the top and the bottom of the surface ---
    vec3 Vp = V - N * vn;
    vec3 shiftWorld = -Vp / vn * (POM_DEPTH * fade);       // blocks
    vec2 dTot = vec2(dot(shiftWorld, T), dot(shiftWorld, B)) * uvPerBlock * atlasSize / tilePx;
    float len = length(dTot);
    if (len > POM_MAX_SHIFT) dTot *= POM_MAX_SHIFT / len;

    vec2 tileUv = tilePx / atlasSize;
    vec2 originUv = originPx / atlasSize;
    vec2 halfTexel = 0.5 / tilePx;

    // --- linear search (layers) + interpolation ---
    float layer = 1.0 / float(POM_STEPS);
    float depthRay = noise * layer;
    vec2 cur = local0 + dTot * depthRay;
    float surf = pomDepthAt(matTexture, cur, originUv, tilePx, tileUv, nScale, nBias, fromNormal);
    vec2 prev = cur;
    float prevSurf = surf;
    float prevDepth = depthRay;

    for (int i = 0; i < POM_STEPS; i++) {
        if (depthRay >= surf) break;
        prev = cur;
        prevSurf = surf;
        prevDepth = depthRay;
        depthRay += layer;
        cur = local0 + dTot * depthRay;
        surf = pomDepthAt(matTexture, cur, originUv, tilePx, tileUv, nScale, nBias, fromNormal);
    }

    float after = surf - depthRay;
    float before = prevSurf - prevDepth;
    float den = after - before;
    float w = abs(den) > 1e-5 ? clamp(after / den, 0.0, 1.0) : 0.0;
    vec2 hit = mix(cur, prev, w);
    float hitDepth = mix(surf, prevSurf, w);

    cavity = mix(1.0, mix(1.0 - POM_CAVITY, 1.0, 1.0 - clamp(hitDepth, 0.0, 1.0)), fade);

    return originUv + clamp(fract(hit), halfTexel, 1.0 - halfTexel) * tileUv;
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
