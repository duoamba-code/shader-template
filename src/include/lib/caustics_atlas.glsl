#ifndef CAUSTICS_ATLAS_INCLUDED
#define CAUSTICS_ATLAS_INCLUDED
// textures/rand.png (dipakai awan) + uniform dunia / waktu
#ifndef WAVE_WORLD_SIGN
#define WAVE_WORLD_SIGN -1.0      // posisi absolut = relPos - WorldOrigin
#endif
#ifndef CAUSTICS_SAMPLER_ONLY
SAMPLER2DARRAY(s_CausticsTexture);
#endif
uniform vec4 WorldOrigin;
uniform vec4 ViewPositionAndTime;   // w = waktu
#endif
