#ifndef FOG_INCLUDED
#define FOG_INCLUDED

#include "common.glsl"

// Needs these uniforms declared by the including shader:
//   FogColor, FogAndDistanceControl, RenderChunkFogAlpha

vec3 calcFogColor() {
    return toLinear(FogColor.rgb);
}

// Standard distance fog driven by the game's own fog parameters.
vec3 applyDistanceFog(vec3 color, float worldDist) {
    float fogFactor = clamp(
        (worldDist / FogAndDistanceControl.z + RenderChunkFogAlpha.x - FogAndDistanceControl.x)
            * FogAndDistanceControl.y,
        0.0, 1.0
    );
    return mix(color, calcFogColor(), fogFactor);
}

#endif
