#ifndef WATER_LEVEL_INCLUDED
#define WATER_LEVEL_INCLUDED

// Height of the water surface above the camera (blocks) while the camera is under water.
//
// Before: a fixed WATER_SURFACE_Y = 62.9 (vanilla sea level). In a world whose water is at another height the
// result was out of range, the code fell back to "surface = 3 blocks above the camera", and that made the
// Snell window cut terrain, caustics / shafts use the wrong plane, etc.
//
// Now: a few fixed screen taps look at what is under water around the camera. A pixel that is d blocks under
// the surface has sky light 1 - d / WATER_SKY_BLOCKS (the same relation waterDepthAt() uses), so its own height
// plus d is the surface height. The camera offset cancels (everything is camera relative). Pixels that are
// shaded (caves, overhangs) look DEEPER than they are, so the lowest estimate is the right one; the estimates
// close to it are averaged to hide the 1-block steps of the sky light.
//
// Needs: s_SceneDepth, s_EmissiveAmbientLinearRoughness, u_invViewProj, sampleDepth, projToWorld, ssrUvToNdc.

#define WATER_LEVEL_COLS 4
#define WATER_LEVEL_ROWS 3
#define WATER_LEVEL_MIN_D 0.5        // blocks: shallower than this the sky light is too close to 1 to say anything
#define WATER_LEVEL_AVG_RANGE 1.5    // blocks above the lowest estimate that still count for the average

float fixedUwSurfRel() {
    float h = WATER_SURFACE_Y - WAVE_WORLD_SIGN * WorldOrigin.y;
    if (h < 0.05 || h > 60.0) h = 3.0;          // not a usable level: guess
    return h;
}

float estimateUwSurfRel() {
#if WATER_LEVEL_MODE == 0
    return fixedUwSurfRel();
#else
    vec2 lsz = vec2(textureSize(s_EmissiveAmbientLinearRoughness, 0));
    float est[WATER_LEVEL_COLS * WATER_LEVEL_ROWS];
    float lowest = 1e9;
    for (int i = 0; i < WATER_LEVEL_COLS * WATER_LEVEL_ROWS; i++) {
        vec2 uv = vec2((float(i % WATER_LEVEL_COLS) + 0.5) / float(WATER_LEVEL_COLS),
                       (float(i / WATER_LEVEL_COLS) + 0.5) / float(WATER_LEVEL_ROWS));
        est[i] = 1e9;
        float d = sampleDepth(s_SceneDepth, uv);
        if (d >= 1.0) continue;                                         // sky: nothing to measure
        float sky = float(texelFetch(s_EmissiveAmbientLinearRoughness, ivec2(uv * lsz), 0).a & 0xFFu) / 255.0;
        float dep = (1.0 - sky) * WATER_SKY_BLOCKS;
        if (dep < WATER_LEVEL_MIN_D || dep > WATER_SKY_BLOCKS - 1.5) continue;   // too shallow to tell / light fully gone
        vec3 wp = projToWorld(vec3(ssrUvToNdc(uv), d), u_invViewProj);
        est[i] = wp.y + dep;
        lowest = min(lowest, est[i]);
    }
    if (lowest > 1e8) return fixedUwSurfRel();                         // nothing measurable on screen
    float sum = 0.0;
    float cnt = 0.0;
    for (int i = 0; i < WATER_LEVEL_COLS * WATER_LEVEL_ROWS; i++) {
        if (est[i] < lowest + WATER_LEVEL_AVG_RANGE) { sum += est[i]; cnt += 1.0; }
    }
    float h = sum / max(cnt, 1.0);
    if (h < 0.05 || h > 60.0) return fixedUwSurfRel();
    return h;
#endif
}

#endif
