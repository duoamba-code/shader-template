# Fix 271: build RenderChunkPrepass / Billboard

Pass DepthOnly dikompilasi tanpa define SEASONS__ON / SEASONS__OFF, jadi v_ditheringAndMaskTinting tidak terdeklarasi.
Syarat deklarasinya diganti menjadi !SEASONS__ON (vertex dan fragment).
