# Water waves (normal map atlas)

- `textures/rand.png` = caustic_atlas_photon.png (512x4096 = 8 layers of 512 px). Layers 1 (cloud Worley volume)
  and 3 are identical to the old cloud atlas, so the clouds are unchanged. Layer 0 = 4 water normal maps (2x2 x 256 px).
- `water/default_water.json`: caustics enabled so the engine binds the atlas, vanilla waves off.
- `WaterPrepass` now declares the `CausticsTexture` buffer; `water_prepass.glsl` perturbs `waterNormal`
  (4 scrolling normal layers, fade to flat 70..220 blocks). Tune with the `WAVE_*` defines.
- The deferred water pass already reads that normal (reflection, SSR, sun glint).

# Refraction + caustics (DeferredWater)

- `lib/water_common.glsl`: shared atlas fetch (`atlasBilinear`), `WAVE_WIND`, `WAVE_WORLD_SIGN`. `clouds.glsl` now includes it
  (it used to declare `s_CausticsTexture` / `WorldOrigin` itself).
- `lib/water_caustics.glsl`: caustics from atlas layers 2 and 5 (min of two drifting layers, squared, RGB dispersion, mean 1).
- `deferred_water.glsl`: the refracted view ray is followed to the bed (thickness from `WaterDepth`), the bed is redrawn from
  `DiffuseLighting` at the refracted pixel, with absorption (`WATER_SIGMA`), sun-shadowed caustics and in-scatter.
  Rejected pixels (sky, objects in front of the water, screen edge) fall back to the old alpha blended water.
  New buffers on DeferredWater: `DiffuseLighting` (slot 8), `WaterDepth` (slot 9); new uniform `ViewPositionAndTime` in
  `src/vanilla/DeferredWater.material.json`.
- Defines: `REFRACTION_ENABLED`, `REFRACT_*`, `WATER_SIGMA`, `CAUSTIC_*`.
- Not done: caustics seen from underwater (camera inside the water).

# Caustics under water (camera inside the water)

- `deferred_mixed_resolution.glsl` (final pass): when `isUnderwaterFog()`, lit surfaces get the caustic pattern, masked by the
  sun shadow map (`volShadow`), face direction, and "not on the surface itself". `UW_CAUSTICS`, `UW_CAUSTIC_STRENGTH`.
- `lib/volumetric_rays.glsl`: underwater shafts are modulated per march step by `waterCausticsLite` (the bent sun ray is followed
  up to the water level), so the shafts become bright strands that move like the caustics and blur with depth.
  `VOL_UW_CAUSTIC`, `VOL_UW_CAUSTIC_AMOUNT`, `VOL_UW_CAUSTIC_BLUR`. `calcUnderwaterRays` got a `time` argument.
- No water mask exists in these passes: the water level is the fixed `WATER_SURFACE_Y` (62.9, sea level) in `lib/water_common.glsl`.
  Lakes / pools at other heights need that value changed.
- `ViewPositionAndTime` added to `src/vanilla/DeferredMixedResolutionSurfaceRadiance.material.json`.
