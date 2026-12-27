#ifndef SHELTER_INCLUDED
#define SHELTER_INCLUDED
// Perlu uniform CameraLightIntensity.
#define VOL_SHELTER_LO 0.25      // skylight kamera di bawah ini = di dalam penuh
#define VOL_SHELTER_HI 0.85      // di atas ini = di luar penuh
float volIndoor() { return 1.0 - smoothstep(VOL_SHELTER_LO, VOL_SHELTER_HI, clamp(CameraLightIntensity.y, 0.0, 1.0)); }
#endif
