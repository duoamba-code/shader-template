#ifndef WATER_SURFACE_Y_INCLUDED
#define WATER_SURFACE_Y_INCLUDED
// Adaptive water level. There is NO sea level constant any more (the old WATER_SURFACE_Y = 62.9 was wrong in any world whose water is not at
// y = 62.9: rivers, lakes, flat worlds, a sea at another height). Like Mirai, the height comes from the data of the frame:
//   * WaterDepth (the engine buffer WaterExtinction reads) = the real surface where it was drawn: exact;
//   * else the sky light of what is under water: the water above a point takes the sky light away (WATER_SKY_BLOCKS blocks to 0), so
//     surface y = y of the point + water depth.
// include after water_common.glsl, space_transf.glsl, ssr.glsl and after s_SceneDepth, s_WaterDepth, s_EmissiveAmbientLinearRoughness are declared.
// g_uwSurfY (declared in water_common.glsl) = absolute y of the surface ABOVE the camera while the camera is under water.

#define UW_EYE_DEFAULT_DEPTH 3.0      // blocks: camera depth assumed when no tap of the frame shows the surface or a lit bed (looking at a dark cave)
#define UW_TAP_MIN_DEPTH 0.5          // blocks of water (sky light) under which a bed pixel is not used as evidence
#define UW_TAP_MAX_FRAC 0.95          // share of WATER_SKY_BLOCKS above which the sky light is 0 (saturated): no information

// Water depth (blocks) above a G-buffer pixel from its sky light.
float uwSkyDepthAt(vec2 uv) {
    uint a = texelFetch(s_EmissiveAmbientLinearRoughness, ivec2(uv * vec2(textureSize(s_EmissiveAmbientLinearRoughness, 0))), 0).a & 0xFFu;
    return (1.0 - float(a) / 255.0) * WATER_SKY_BLOCKS;
}

// Surface y (absolute) from one screen tap. Returns -1 for exact (WaterDepth), -2 for a bed estimate in `ok`; x = y, y = kind (0 none, 1 bed, 2 exact)
vec2 uwSurfaceTap(vec2 uv, float camAbsY) {
    float sd = sampleDepth(s_SceneDepth, uv);
    float wd = sampleDepth(s_WaterDepth, uv);
    vec2 ndc = ssrUvToNdc(uv);
    if (waterDepthValid(wd, sd)) {
        vec3 P = projToWorld(vec3(ndc, wd), u_invViewProj);
        float ry = P.y / max(length(P), EPS_4);
        if (P.y > 0.0 && ry > 0.03) return vec2(P.y + camAbsY, 2.0);
    }
    if (sd < 1.0) {
        vec3 P = projToWorld(vec3(ndc, sd), u_invViewProj);
        float d = uwSkyDepthAt(uv);
        if (d > UW_TAP_MIN_DEPTH && d < WATER_SKY_BLOCKS * UW_TAP_MAX_FRAC) {
            float y = P.y + camAbsY + d;
            if (y > camAbsY) return vec2(y, 1.0);
        }
    }
    return vec2(0.0, 0.0);
}

// Camera under water: absolute y of the surface above it. Six taps spread over the screen.
// The old version took the exact taps if any, else the bed taps, else a default: whole classes switched on and off as the view moved (a tap
// crossing the edge of the screen's data), the depth jumped by several blocks from one frame to the next and the eye light, i.e. the brightness
// and colour of the whole fog, flickered. Now ONE weighted mean: exact taps weigh 1, bed taps 0.5, plus a weak prior (the default depth), so a
// tap that appears or disappears moves the result by a fraction, never by the whole difference between two classes.
#define UW_PRIOR_WEIGHT 0.03   // was 0.6: the prior is camera + 3 blocks, so the wave plane of the Snell window rode up and down with the player
float uwEstimateSurfaceY(float camAbsY) {
    float sum = (camAbsY + UW_EYE_DEFAULT_DEPTH) * UW_PRIOR_WEIGHT;
    float wsum = UW_PRIOR_WEIGHT;
    for (int i = 0; i < 6; i++) {
        vec2 uv = i == 0 ? vec2(0.50, 0.50) : (i == 1 ? vec2(0.25, 0.30) : (i == 2 ? vec2(0.75, 0.30)
                : (i == 3 ? vec2(0.25, 0.72) : (i == 4 ? vec2(0.75, 0.72) : vec2(0.50, 0.12)))));
        vec2 t = uwSurfaceTap(uv, camAbsY);
        float w = t.y > 1.5 ? 1.0 : (t.y > 0.5 ? 0.5 : 0.0);
        sum += t.x * w;
        wsum += w;
    }
    return sum / wsum;
}

// Surface y (absolute) of the water over a bed pixel that has no WaterDepth (camera outside): bed y + water depth, at least `minDepth`.
float uwBedSurfaceY(float bedAbsY, float skyDepth, float minDepth) {
    return bedAbsY + max(skyDepth, minDepth);
}
#endif
