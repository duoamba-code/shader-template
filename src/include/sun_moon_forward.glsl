#include "lib/bgfx_uniforms.glsl"

// The textured sun / moon quad is removed on purpose: the sun and the moon are now drawn by the sky
// shader as a round, bright Mie phase glow (lib/atmosphere.glsl, calcSunMoonGlow). This material only
// has to exist, so the vertex shader collapses the quad (nothing is rasterised) and the fragment
// shader writes nothing.

///////////////////////////////////////////////////////////
// VERTEX SHADER
///////////////////////////////////////////////////////////
#if SHADER_STAGE__VERTEX
void main() {
    gl_Position = vec4(0.0);
}
#endif //SHADER_STAGE__VERTEX

///////////////////////////////////////////////////////////
// FRAGMENT SHADER
///////////////////////////////////////////////////////////
#if SHADER_STAGE__FRAGMENT
out vec4 fragColor;
void main() {
    fragColor = vec4(0.0);
}
#endif //SHADER_STAGE__FRAGMENT
