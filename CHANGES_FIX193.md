# Fix 193 (belum dikompilasi, belum diuji di game). Dasar: fix 192
- Cahaya langsung: Oren-Nayar (DIRECT_DIFFUSE_ORENNAYAR, pengali Lambert, sigma = kekasaran).
- SSAO baru (lib/ssao.glsl) pada ambient saja; setelan SSAO_* di common.glsl.
