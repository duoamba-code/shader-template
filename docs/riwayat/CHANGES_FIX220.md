# fix 220 (belum di-compile, belum diuji di game)
- Basah / genangan / riak hujan ditulis di RenderChunk prepass; tidak lagi di pass deferred.
- SSR genangan lewat pass SSR (termasuk emissive fix 219). pbrCloudReflection dihapus.
- Perbaikan bug fix 218: openAir berada di dalam guard CLOUD_ENABLED (0), jadi kebocoran vol light off belum tertutup.
