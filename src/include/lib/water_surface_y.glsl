#ifndef WATER_SURFACE_Y_INCLUDED
#define WATER_SURFACE_Y_INCLUDED
// Fix 87: NO estimated water level any more.
// The old uwEstimateSurfaceY() (6 screen taps -> one weighted "surface y", g_uwSurfY) is gone: it moved with whatever the taps saw, so everything
// that used it (Snell window plane, mirror origin, eye light, horizon of the under water sky) slid with the player = the odd line that followed
// the camera. Under water nothing needs a height now:
//   * fog / sky: function of distance and view direction only (lib/water_medium.glsl),
//   * Snell window: the real surface point when the engine WaterDepth is valid, else a pattern that depends on the view direction only.
// What is left here is the sky-light depth of ONE bed pixel (a property of that pixel, not of the player) and the surface plane over a bed pixel
// for water seen from OUTSIDE that has no WaterDepth texel. Both passes (final + water) call the same function so they agree on who draws the mirror.
// include after water_common.glsl, space_transf.glsl and after s_EmissiveAmbientLinearRoughness is declared.

// Water depth (blocks) above a G-buffer pixel from its sky light.
float uwSkyDepthAt(vec2 uv) {
    uint a = texelFetch(s_EmissiveAmbientLinearRoughness, ivec2(uv * vec2(textureSize(s_EmissiveAmbientLinearRoughness, 0))), 0).a & 0xFFu;
    return (1.0 - float(a) / 255.0) * WATER_SKY_BLOCKS;
}

// Camera OUTSIDE the water, bed pixel without a valid WaterDepth texel: the surface plane is bed y + water depth (sky light, at least minDepth),
// camera relative, it must lie IN FRONT of the bed along the ray. No camera height, no sea level. false = no surface here.
bool outsideSurfaceOverBed(vec3 bedPos, float skyDepth, float minDepth, out vec3 S) {
    S = vec3(0.0);
    float dBed = length(bedPos);
    vec3 vd = bedPos / max(dBed, EPS_4);
    if (abs(vd.y) < 1e-3) return false;
    float ySurfRel = bedPos.y + max(skyDepth, minDepth);
    float tS = ySurfRel / vd.y;
    if (!(bedPos.y < ySurfRel - 0.05 && tS > 0.0 && tS < dBed - 0.05)) return false;
    S = vd * tS;
    return true;
}
#endif
