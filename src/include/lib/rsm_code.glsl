#ifndef RSM_CODE_INCLUDED
#define RSM_CODE_INCLUDED

// Warna RSM diselipkan di bit bawah kedalaman shadow map (24 bit / float).
// Satu texel = satu kanal 5 bit: ch = (x + 2y) % 3, jadi tiap blok 2x2 (satu textureGather) memuat R, G, B.
// Dalam satuan 2^-24: base (kelipatan 512) + 4 * (warna5 * 4 + cek2) + 2. Dua bit bawah = pengaman: D24 bisa meleset +-1.
int rsmCheck(ivec2 p, int v) { return (p.x + p.y * 3 + v + 1) & 3; }

float rsmEncodeDepth(float z, vec3 color, ivec2 p) {
    int ch = (p.x + 2 * p.y) % 3;
    int v = int(clamp(color[ch], 0.0, 1.0) * 31.0 + 0.5);
    // dibulatkan MENJAUHI cahaya (paling banyak 2^-14), supaya tidak menambah shadow acne
    int base = (min(int(z * 32768.0), 32766) + 1) * 512;
    return float(base + (v * 4 + rsmCheck(p, v)) * 4 + 2) / 16777216.0;
}

// -1 = texel ini bukan ditulis writer RSM (entity dll.)
int rsmDecode(float d, ivec2 p) {
    int code = int(floor(d * 4194304.0)) & 127;
    int v = code >> 2;
    return (code & 3) == rsmCheck(p, v) ? v : -1;
}

#endif
