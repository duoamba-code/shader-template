# fix 221 (belum di-compile, belum diuji di game)
- Build error fix 220: applyRainPrepass tersisip di dalam applyRainDeferred (src/include/lib/rain_wet.glsl).
  Penutup `#endif` dan `}` dipindah ke akhir applyRainDeferred.
