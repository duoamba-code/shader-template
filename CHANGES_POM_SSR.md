# POM v2 + SSR v2

Files changed: lib/materials.glsl, renderchunk_prepass.glsl, lib/ssr.glsl,
deferred_water.glsl, deferred_mixed_resolution.glsl (only the traceSSR call).

## POM
- Tile frame from geometry (vertex passes chunk-local block position): no atlas-grid guessing,
  no blue edge lines, tileable by construction (fract wrap inside the block's own tile).
- Linear search + binary refine (exact hit, no layer banding, noise off by default).
- Grazing angles: shift is scaled down, not clamped (no smearing).
- Depth of the hit -> AO (vanillaAO) + light albedo darkening.
- RGB-normal-only textures: wide low-pass + soft saturation, shallow depth (no needles).
- Debug: POM_DEBUG_TILE 1 shows fract(block position); the gradient must restart at each block edge.

## SSR
- Screen-space march (even pixel stride, perspective-correct depth) instead of growing world steps.
- Point-sampled depth, bias against self intersection, thickness scaled by distance,
  silhouette rejection, back-face rejection with the G-buffer normal.

## v5
- POM only on the opaque prepass (no plants/leaves/crossed quads -> no tile lines); frame sanity checks.
- Hi-res POM: layers follow the shift in texels, height lookups are mip-blurred on 64x+ textures,
  wider kernel for normal-derived height, depth 0.10, max shift 0.30.
- Sky: SKY_SATURATION (common.glsl) replaces the +15% saturation boost; weaker warm sun tint.
- Godrays: colour blended towards the chroma of the local sky (GODRAY_SKY_TINT).

## v6
- POM skipped on partial faces (stairs, slab sides, walls, bars): vertex flag from in-plane fractional positions.
- NaN/Inf guards: prepass (normal, albedo, MER, AO), GGX half vector, final colour of surface + water passes.
- SSR on surfaces reflects a normal blended towards the flat face (SSR_NORMAL_SMOOTH) -> no sparkles on hi-res metals.
- Godrays: slight blue bias (GODRAY_BLUE), GODRAY_SKY_AMOUNT 0.9 so shafts continue into the sky.

## v7
- POM, RGB normal-only textures (pebbles etc.): the height is now REBUILT by integrating the normal map's slopes
  along POM_NORMAL_DIRS rays (tapered sum, radius POM_NORMAL_RADIUS) instead of detecting dents.
  Pebbles become real half-round domes (round top, steep flanks, deep gaps) instead of flat embossed plateaus.
  Directions are taken in texture space and mapped to the tile frame (J), so rotated faces integrate correctly.
  Height -> depth uses a logistic curve (POM_NORMAL_GAIN): the tops are never cut flat.
- POM_DEPTH 0.10 -> 0.14, POM_MAX_SHIFT 0.30 -> 0.34, fade 16..30 blocks, refine 6 steps, hi-res height blur 0.75 -> 0.5.
- Debug: POM_DEBUG_HEIGHT 1 shows the rebuilt height (domes bright). Flags if the convention of your maps differs:
  POM_NORMAL_INVERT (pebbles look like pits), POM_NORMAL_FLIP_Y (relief looks skewed / only works in one direction).
- Godrays: shaft colour = SUN colour on terrain and in the sky (GODRAY_SKY_TINT 0, blue bias removed),
  GODRAY_SUN_SATURATION 1.25 keeps it from washing out to white over the blue sky.

## v8
- Godrays (lib/godrays.glsl) are now the LIGHT part only: 14 samples, short march (GODRAY_LENGTH 0.30), tight
  falloff and phase (GODRAY_PHASE_POWER 6). New sun glow: bright core that fades out (GODRAY_CORE_STRENGTH /
  GODRAY_CORE_SIZE) + soft halo (GODRAY_HALO_*), angle based, sky only (a little halo over terrain).
- Volumetric rays (lib/volumetric_rays.glsl, called from the SurfaceRadiance pass in deferred_mixed_resolution.glsl):
  VOL_STEPS shadow-map lookups along the view ray through hazy air, sky and terrain, colour = the light's own colour
  (sun by day, orange dusk, dim moon). Per frame jitter (VOL_TEMPORAL) for the engine TAA to accumulate.
  The SurfaceRadiance material now declares the ShadowCascades buffer (slot 8, SpecularLighting moved to 9).
  PopulateVolume / VolumetricsShadows stay stubs on purpose (see the header of volumetric_rays.glsl).
- POM self shadow (POM_SHADOW, lib/materials.glsl): from the POM hit point the light is marched (8 steps, 5 for
  normal-only textures) through the same height field, soft penumbra (POM_SHADOW_SOFT). The prepass has no height
  data downstream, so a shadowed texel gets its normal turned away from the light (POM_SHADOW_NORMAL_TILT): the
  direct light fades out, ambient stays. Uses the prepass uniform LightWorldSpaceDirection (sign independent).


## v9
- Screen space god rays removed (lib/godrays.glsl deleted, call removed from the SurfaceRadiance pass). The shadow-map
  volumetric rays (lib/volumetric_rays.glsl) are the only shafts now.
- Sun / moon textures removed: SunMoonForwardPBR collapses its quad and writes nothing. Replaced by a Mie phase glow
  (lib/atmosphere.glsl, calcSunMoonGlow): round disc (SUN_DISC_*) + tight HG lobe (SUN_MIE_CORE_*) + wide HG halo
  (SUN_MIE_HALO_*), sun colour from the atmosphere transmittance (orange when low). The moon has its own MOON_* set.
  Used by the sky pixels (fog.glsl calcSkyOrFogColor, full) and the haze / reflections (calcAerialColor, halo only).
- Water BRDF (deferred_water.glsl, lib/pbr.glsl):
  * reflection weight = split-sum env BRDF (envBRDFApprox) with WATER_ROUGHNESS, not plain Schlick
  * sun / moon glint = Cook-Torrance (Smith visibility, Schlick Fresnel) with the real shadow map
  * specularGGXStretched(): anisotropic GGX, widened along the direction of the light. The lower the sun, the longer
    the glint (WATER_GLINT_STRETCH, WATER_GLINT_STRETCH_ELEV) and the peak is kept (WATER_GLINT_KEEP): long path, not a
    small dot. WATER_SUN_RADIUS makes the sun reflect as a round disc. The glint is lifted above the water alpha.
  * when waves come: perturb `waterNormal` in water_prepass.glsl; WATER_ROUGHNESS can then follow the wave slope variance.
- Volumetric rays underwater (VOL_UW_*): same shadow-map march, denser medium, blue-green, phase evaluated for the sun
  direction bent by refraction (Snell), brighter towards the surface.
- POM: only optimisations that give the SAME result remain (v9 first tried fewer layers / Illinois refine / adaptive
  shadow steps; those changed the look and were reverted):
  * height / slope lookups use ONE folded affine uv map (pomTileUvN) instead of tile uv -> * nScale + nBias per tap
  * self shadow loop stops once fully occluded (occ >= 1)

## v9b
- POM back to the original search (POM_MIN_STEPS 10, 6 binary refine steps, full shadow steps).
- Night sky: the blue atmosphere night and its procedural stars are replaced by calcNightSky() (atmosphere.glsl,
  NIGHT_SKY_*): near black neutral-violet, faint horizon glow, a bit more towards the moon.
- Moonlight (lighting.glsl): MOON_LIGHT_COLOR ~0.4 cool white (was ~0.1 saturated blue) -> real direct light and readable
  shadow-map shadows at night. NIGHT_AMBIENT_COLOR is quieter and nearly neutral. The warm penumbra band is gated on
  "light is warm" instead of "light is bright", so it does not appear in moonlight.
- Lightmap: block light is ADAPTIVE (common.glsl, adaptBlockLight), not forced by time of day. The lift depends on how
  dark the pixel is (sky ambient x skyLightmap^2) and on how weak the block light is (soft knee), so: daylight outdoors
  = unchanged, night outdoors / caves / deep shade = weak torch light is lifted (ADAPT_BLOCK_BOOST), the area right
  next to a torch is not blown out. The engine ambient floor still drops at night (NIGHT_AMBIENT_FLOOR_KEEP).

## v9d
- Water glint: stretch 8 -> 4, the lobe also widens with the stretch (width ~ stretch^0.4: soft streak, not a thin line),
  WATER_SUN_RADIUS 0.08, WATER_GLINT_KEEP 0.6, and the stretch only applies where the view is grazing (looking steeply
  down the glint stays round, no streak running to your feet).
- Adaptive POM (materials.glsl): the height source is chosen per texture:
  1. heightmap flag, or a GREY texel in the normal slot (tolerant test, POM_GREY_TOLERANCE; the old exact r==g==b failed
     with 1-2/255 rounding). The same grey test now also fixes normal mapping of grey "normal" textures.
  2. RGB normal map -> height rebuilt from slopes (unchanged).
  3. no PBR data at all (plain 16x packs, pbrTextureId invalid) -> height from the brightness of the colour texture
     (POM_ALBEDO_FALLBACK, _GAIN, _DEPTH). Set POM_ALBEDO_FALLBACK 0 to turn it off.
  Colour-encoded edge normals (hasEnc, not grey) still have no usable height: no POM there.
- Low-res tiles get more depth in blocks (POM_LOWRES_DEPTH_MUL 1.6 at 16px, fading to x1 at POM_LOWRES_PX_FULL 64px),
  so the relief is as visible in texels; hi-res (>= 64px) is unchanged.

## v10
- Sun (lib/atmosphere.glsl, calcSunMoonGlow): the old tight Mie lobe + faint halo is replaced by a soft white-hot disc
  (SUN_DISC_*) and three glare lobes: inner glow, mid glare, wide veil (SUN_INNER_*, SUN_MID_*, SUN_WIDE_*). The glare
  colour is a SATURATED warm sun colour (atmosphere transmittance x SUN_GLARE_TINT): the per channel Hable tonemap
  desaturates everything, so a "sun coloured" value that is not strongly orange ended up grey. Low sun (sunset)
  makes the glare stronger and wider (SUN_GLARE_LOW_BOOST / _SPREAD), like the reference photo. Haze over terrain
  gets the broad lobes only. Moon unchanged.
- POM for colour-encoded edge normals (16x / 32x pixel-art packs, kPBRHasEncNormalTexture): before, `return uv` = no
  parallax, only the normal map. Now the height is rebuilt from the edge steps of the texels (pomHeightFromEnc,
  POM_ENC_*), tile-wrapped with texelFetch. A tile whose middle texel is grey with alpha 1 is a plain heightmap and
  uses the normal heightmap path. POM_ENC_HEIGHT 0 = use the brightness of the colour texture instead.
  If relief looks inverted: POM_ENC_INVERT 1. Check the height with POM_DEBUG_HEIGHT 1.

## v11
- Low-res RGB normal maps (8x / 16x): the integration radius is never smaller than POM_NORMAL_MIN_RADIUS_TEXELS (2.4 texels),
  contrast is kept constant (gain scaled by the radius ratio), and tiles below 16px get up to +50% depth.
- POM_DEBUG_SOURCE 1 (lib/materials.glsl): colours every block by the path POM chose, to see WHY a pack shows no parallax:
  green = heightmap / grey normal, blue = RGB normal, yellow = edge-encoded normal, magenta = colour brightness,
  red = tile frame rejected (derivative checks), grey = skipped on purpose (far, grazing angle, stairs / slabs / plants),
  black = no POM at all (should not happen on terrain). pomParallax() got one more out parameter (dbgSource).
- Grayscale with black = high: POM_HEIGHT_INVERT 1.

## v12
- Smooth relief: the atlas is read point filtered when magnified, so textureLod() on the height gave staircase contours
  (one step per texel). pomBilinearGather() does true bilinear by hand with textureGather (the gather is centred on the
  midpoint of the 4 texels, positions are already kept inside the tile by the inset). Used for: heightmap / grey normal,
  colour brightness height, and the slope taps of the RGB-normal height (2 gathers per tap, z rebuilt from xy).
  POM_SMOOTH 1, POM_SMOOTH_MAX_PX 96 (bigger tiles keep the mip blurred lookup), POM_SMOOTH_NORMAL 1 (set 0 if the RGB-normal path
  is too slow). The colour texture and the shading normal stay texel based (pixel look); edge-encoded normals stay stepped.
