# Fix 167 (belum dikompilasi, belum diuji di game)
- Kabut hujan jarak dekat: RAIN_NEAR_FOG_* (common.glsl), dipakai atmAerial + langit horizon + tepi render. Permukaan tertutup atap tidak diberi kabut.
- Basah mengikuti PBR: penggelapan menurut kekasaran; genangan dibentuk relief normal map dan texel gelap (WET_PBR_SHAPE); air di celah (WET_CREVICE).
- Ambang pantulan genangan 0.08 (menahan biaya SSR).
