#!/usr/bin/env python3
"""Exit 0 if a small BMP screenshot shows more than a blank screen under the status bar.

Usage: is_drawn.py tiny.bmp   (standard library only: macOS runners don't have Pillow)
"""
import struct
import sys


def main() -> int:
    data = open(sys.argv[1], "rb").read()
    pixels = struct.unpack_from("<I", data, 10)[0]
    width, height = struct.unpack_from("<ii", data, 18)
    step = struct.unpack_from("<H", data, 28)[0] // 8
    row_size = (width * step + 3) // 4 * 4
    rows = [data[pixels + y * row_size:pixels + y * row_size + width * step] for y in range(abs(height))]
    if height > 0:  # stored bottom row first
        rows.reverse()
    below = rows[len(rows) // 8:]
    colors = {row[x:x + 3] for row in below for x in range(0, len(row), step)}
    return 0 if len(colors) > 3 else 1


if __name__ == "__main__":
    sys.exit(main())
