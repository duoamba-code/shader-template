# Fix 269: SSGI (SSPT) dihapus

- Dihapus: pelacakan sinar GI, blur 3x3, denoise spasial, semua define SSPT_* dan GI_TEMPORAL.
- SSR tidak berubah: piksel roughness >= 0.6 tetap tanpa pantulan (SSR_ROUGH_MAX).
- Sky bounce dipertahankan (tanpa oklusi dari sinar). Matikan dengan SKY_BOUNCE_STRENGTH 0.
- Uniform dan sampler tidak dibuang.
