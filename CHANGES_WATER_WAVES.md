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

# Fix round (screenshots)

- Underwater shafts: the phase and the caustic strands used the Snell-bent direction, which made a second, vertical light centre next to
  the real (slanted) sun. `VOL_UW_BEND 0` now uses the real direction for both.
- Refraction/caustics from above never ran: `worldPos` came from `SceneDepth`, which is probably the BED depth, so the water thickness was 0.
  The water surface is now the nearer of `SceneDepth` / `WaterDepth`, the bed the farther.
- `REFRACT_STRENGTH` (3.0) exaggerates the bend. `CAUSTIC_SPEED` 0.6 -> 3.0.
- `WATER_DEBUG` in deferred_water.glsl: 1 = mask colours (R bed found, G pixel accepted, B final), 2 = clock test (grey must flash).

# Water fog / fresnel / clouds (fix2)

- Clouds: `CLOUD_STEPS` 28 -> 20 (`lib/clouds.glsl`).
- Water fresnel up: `WATER_FRESNEL_F0` 0.05 and `WATER_FRESNEL_GAIN` 1.6 on the split-sum curve (`deferred_water.glsl`). The sun glint
  still uses the physical `WATER_F0`.
- New `lib/water_medium.glsl`: water as a participating medium (Beer-Lambert transmittance `WATER_SIGMA_A + WATER_SIGMA_S`, single
  scattering in-scatter, medium light from the sun / sky / night). The game's distance fog is no longer used under water:
  `fog.glsl` (`applyAerial`, `calcAerialColor`, `calcSkyOrFogColor`, `calcFogAmount`) uses the medium when `isUnderwaterFog()`.
- 1:1 inside / outside: the water pass (camera outside, bed seen through the surface) calls `applyWaterFog(bed * waterLightAtten(depth), thickness, dir)`;
  the final pass (camera inside) calls the same `applyWaterFog` through `applyAerial`, and the same `waterLightAtten` for terrain.
  Same coefficients, same in-scatter light (it only depends on sun / rain, never on where the camera is).
- Water surface seen from under water: total internal reflection with the exact Fresnel (`waterFresnelFromBelow`), SSR of the underwater
  scene (hit = `DiffuseLighting` x `waterLightAtten`, fogged along the ray), the water medium where the ray misses. Alpha = Fresnel, so the
  Snell window stays transparent.
- Not done: biome water colour (the old vanilla fog colour carried it); sky seen through the Snell window.

# Snell window, refraction check, cloud approach (fix3)

- Snell window (`deferred_water.glsl`, camera under water): the view ray is refracted water -> air (wave normal included) and the sky
  (`calcOpenSkyColor`, new in `lib/fog.glsl`: the above-water sky + sun / moon disc, independent of the under-water camera flag) with clouds
  is shown inside the critical angle; beyond it the surface is the SSR / medium mirror (Fresnel 1). Where the sky is visible the surface is
  opaque (mirror + window), elsewhere it is the mirror blended by the Fresnel term. The fog of the camera -> surface leg is applied after.
- Refraction + caustics from outside: they only run when the bed depth is known. `WaterDepth` is an engine buffer (WaterExtinction uses it) but
  it was ADDED to the DeferredWater material by hand; if the engine does not bind it for this pass it reads a constant and refraction silently
  stays off. The pass now checks `wdOk`; without it it uses the single SceneDepth: a point under sea level (`WATER_SURFACE_Y`) is the bed and
  the surface is the sea plane. `WATER_DEBUG 3`: R = WaterDepth valid, G = sea-plane fallback in use, B = refraction applied.
- Clouds in the water reflection are only marched where SSR did not hit (the hit scene, e.g. a mountain, hides them) and the march is skipped
  otherwise.
- Clouds come closer faster: `CLOUD_REF_Y` 64, `CLOUD_REACH_Y` 200. The layer sinks by (k - 1) * (cameraY - REF) with
  k = (BASE - REF) / (REACH - REF), so the cloud base is level with the player at y = REACH (and unchanged at ground level).
  `CLOUD_REACH_Y = CLOUD_BASE_Y` turns it off. All cloud rays use the same `clLocal`, so light shafts / reflections stay consistent.
- Terrain blocks clouds: the final pass marches each cloud ray only up to the depth buffer distance (`tScene`), so a mountain in front hides the
  cloud behind it and cloud inside the mountain is not drawn.

# Magenta fix + caustics seen from outside (fix4)

- Magenta on the water (outside and inside): the caustic colour dispersion looped over the channels with a dynamic `r[c]` index and a
  strong red/blue split; `waterCaustics` now uses three explicit taps, `CAUSTIC_COLOR_KEEP` 0.5 (0 = white caustics) and a clamp.
- The sky + cloud colour used by the water reflection and the Snell window is capped (`CLOUD_HDR_MAX` 24).
- New `WATER_DEBUG 4` (caustic multiplier only) and `WATER_DEBUG 5` (reflected sky + clouds only), both shown x0.5: set the one that
  shows magenta to find the culprit if it is still there.
- Caustics from outside the water: the vanilla pack does it in `DeferredMixedResolutionCaustics` (CausticsMultiplierPass, a
  per-pixel multiplier on the sun light in `DirectionalLightingPass`) without any water mask. Here the final pass
  (`deferred_mixed_resolution.glsl`) now also applies `waterCaustics` to pixels below `WATER_SURFACE_Y` that are open to the sky
  (sky light > 0.55) when the camera is NOT under water, so the lake / sea bed seen through the surface has caustics even where the
  refraction redraw in the water pass is rejected. Same sun-shadow / facing / lit-by-sun masks as the under-water version.

# NaN guards + water body mask from Mirai (fix5)

- How Mirai detects water: no depth tricks. `DeferredMixedResolutionCaustics` (CausticsMultiplierPass) writes `vec4(0, 1, 1, 1)`; the engine only
  runs that pass over the pixels inside a water body (buffer cleared to 1 elsewhere), so `CausticsMultiplier.r < 1` = under water.
  `DirectionalLightingPass` copies it to `fragData1.r` (SpecularLighting), the final pass reads `s_SpecularLighting.r < 1` as `isWaterbody`.
  Mirai multiplies the sun light by its caustic there; it has no SSR / refraction in its water pass.
- Template now does the same: caustics pass writes the mask, lighting prepass forwards it, the final pass uses it
  (`WATERMASK_ENABLED 1`; set 0 for the old "below sea level + open sky" fallback) for the caustics seen from OUTSIDE the water.
  Still needs `uwD > 0.5` (sea level `WATER_SURFACE_Y`), so lakes at other heights get no caustics yet.
- Magenta = probably NaN (SSR / glint / blend): `san()` / `san(vec3)` in `lib/common.glsl` (NaN fails both compares -> 0). Applied to the SSR
  confidence + hit colour, sky/cloud reflection, glint, refraction result, fresnel, final colour PER CHANNEL, and the ALPHA (it was never
  guarded: a NaN alpha poisons the blend). The refraction result is only blended `if (v > 0.0)` because `mix(a, NaN, 0.0)` is NaN.
  Final pass: reflection hit/sky colour scrubbed, per channel guard instead of `dot < 1e8`.

# Magenta fix (fix6)

- DeferredWater sampled `DiffuseLighting` and `WaterDepth`, which the vanilla material does not list. Both removed.
- Under-water SSR hits are re-lit from the G-buffer (`shadeHit`). `REFRACTION_ENABLED 0` (no lit scene colour in this pass).

# Water fog + refraction from outside (fix7)

- Final pass: bed pixels under the sea plane (water mask) are offset by the wave normal (refraction) and get `applyWaterFog`.
- Water pass above water: reflection only, alpha = fresnel. Wave normals moved to `lib/water_waves.glsl`.

# Clouds from the plain35 simulation + faster caustics (fix8)

- `CAUSTIC_SPEED` 3 -> 9.
- `clouds.glsl`: same shape, morph, wind and light formula as the simulation; `CLOUD_UNITS` 2.

# Fix 12
- Snell window: scene di atas air + langit + awan (final pass), permukaan dari bawah hanya cermin (alpha = Fresnel), tepi mengikuti gelombang (UW_WAVE_GAIN).
- Vol rays dalam air: pusat mengikuti matahari yang dibiaskan, beam radial + inti lembut (VOL_UW_BEAMS, VOL_UW_CORE).
- Caustic timbul (CAUSTIC_RELIEF, CAUSTIC_BEND, satuan blok). Air dari atas lebih gelap di tengah (WATER_CENTER_TINT).

# Fix 13 (lighter + one logic)
- Vol rays: `calcVolumetricRays` + `calcUnderwaterRays` -> ONE `calcVolRays(uw, ...)` (same loop, medium picked once per pixel), and the code the
  final pass and the water pass both repeated (celestial fade, cloud beams, cloud transmittance) -> `volSceneRays()`. Each pass is ONE call.
  Fewer samples on short rays (`4 + rayLen * 0.2`, max VOL_STEPS); under water ONE shadow lookup per step (entry point at the surface,
  `VOL_UW_LOCAL_SHADOW 1` brings the second one back); Snell window pixels with total reflection skip the march; the water pass skips it
  from below where alpha ~ 0 (the final pass already did it).
- Caustics: `waterCaustics` (RGB, 6 fetches) + `waterCausticsLite` -> ONE scalar `waterCaustic(cu, t, fw, contrast)`. The relief and the small
  colour split come from the same 3 taps.
- Water pass: dead refraction block (REFRACTION_ENABLED 0, WaterDepth never bound) removed, shared `ssrUvToNdc` / `ssrProject` in ssr.glsl.
- Unused functions removed: applyDistanceFog, calcFogColor, calcVanillaFogFactor, blendRNM, clEvoShape, projToView, viewToProj,
  unpackSubsurface, calcDirectionalLight.
- POM 16x / 32x pack (colour-encoded normals): the height is BILINEAR between texel centres (was constant per texel = staircase).
  The 4 corners share their fetches (convolution form), 8 * POM_ENC_RADIUS fetches per lookup. Detection unchanged: see POM_DEBUG_SOURCE 1
  (yellow = edge-encoded normals).

# Fix 14 (same picture, fewer instructions)
- Final pass: the colour of the light (`calcBaseLighting`) comes from the vertex stage as a flat varying (was per pixel).
- Final pass: `uwD` reuses `bedDepth` (the same value), the water mask is not read again for the caustics test, `waterFogDepthAt` reads the
  mask once less and skips the depth fetch of taps outside the water.
- `atlasBilinear`: integer `%` -> bit mask (tiles are 512 / 256 px). Used by every wave, caustic and beam tap.
- Water pass: the sky haze colour is only computed where the surface is open to the sky.
