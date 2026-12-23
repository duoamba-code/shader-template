# fix 155 (basah saat hujan)
- lib/rain_wet.glsl: lapisan basah tipis + genangan worley dari atlas rand.png (CausticsTexture, slot 2), ditulis ke G-buffer (SSR + PBR ikut).
- Uniform SunColor dan WorldOrigin ditambahkan ke RenderChunkPrepass.
- Saat hujan, march awan untuk pantulan blok licin dimatikan.
- Belum dikompilasi / dites di game.
