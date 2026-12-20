# Draws the four small textures the charts are made of, as 32-bit TGA files in Art.
import math, os, struct
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "Art")

def tga(name, w, h, alpha):   # white, with alpha(x, y) from 0 to 1; y runs down
    rows = []
    for y in range(h - 1, -1, -1):   # bottom row first
        rows.append(b"".join(struct.pack("BBBB", 255, 255, 255, round(255 * max(0, min(1, alpha(x, y))))) for x in range(w)))
    with open(os.path.join(out, name + ".tga"), "wb") as f:
        f.write(struct.pack("<BBBHHBHHHHBB", 0, 0, 2, 0, 0, 0, 0, 0, w, h, 32, 8) + b"".join(rows))

def disc(size, radius, soft):
    c = (size - 1) / 2
    return lambda x, y: (radius - math.hypot(x - c, y - c)) / soft + 0.5

tga("fade", 8, 64, lambda x, y: (1 - y / 63) ** 1.7)                        # under a curve: strong at the top
tga("stroke", 8, 8, lambda x, y: (0.12, 0.75, 1, 1, 1, 1, 0.75, 0.12)[y])   # a line with soft edges
tga("dot", 32, 32, disc(32, 14.5, 1.5))
tga("glow", 64, 64, lambda x, y: math.exp(-((x - 31.5) ** 2 + (y - 31.5) ** 2) / 220) - 0.02)
