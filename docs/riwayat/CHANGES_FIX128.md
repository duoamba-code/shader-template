# Fix 128: build error + refleksi PBR

- Build: `MIST_*` dan `gMistTod` dipindah ke atas `setupAtmosphere()`.
- Refleksi awan di blok PBR (roughness < 0.35): `pbrCloudReflection` di pass akhir. `PBR_CLOUD_REFL 0` = mati.
- Refleksi langit: langit cadangan tanpa tekstur jika `rand.png` tidak ter-bind di DeferredIndirectSpecular.
- Langit pantulan tidak lagi diredam kuadrat (`INDIRECT_SKY_POWER`).

Belum dikompilasi.
