#ifndef CAUSTICS_ATLAS_INCLUDED
#define CAUSTICS_ATLAS_INCLUDED
// textures/rand.png + uniform dunia / waktu
// Layer (tile 512x512): 0 = normal air (4 x 256 px), 1 = Worley 3D awan, 2 = blue noise, 3 = sky atlas.
// Tile baru: python tools/add_tile.py gambar.png  -> layer 4, 5, dst.
#define BLUENOISE_LAYER 2
#ifndef WAVE_WORLD_SIGN
#define WAVE_WORLD_SIGN -1.0      // posisi absolut = relPos - WorldOrigin
#endif
#ifndef CAUSTICS_SAMPLER_ONLY
SAMPLER2DARRAY(s_CausticsTexture);
#endif
uniform vec4 WorldOrigin;
uniform vec4 ViewPositionAndTime;   // w = waktu
#endif
