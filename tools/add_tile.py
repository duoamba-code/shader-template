#!/usr/bin/env python3
"""Append one 512x512 tile as a new layer of pack/textures/rand.png."""
import sys
from pathlib import Path
from PIL import Image

tex = Path(__file__).resolve().parent.parent / "pack/textures/rand.png"
atlas = Image.open(tex).convert("RGBA")
tile = Image.open(sys.argv[1]).convert("RGBA")
if tile.size != (512, 512):
    sys.exit("tile harus 512x512")
out = Image.new("RGBA", (512, atlas.height + 512))
out.paste(atlas, (0, 0))
out.paste(tile, (0, atlas.height))
out.save(tex)
print("ditambahkan sebagai layer", atlas.height // 512)
