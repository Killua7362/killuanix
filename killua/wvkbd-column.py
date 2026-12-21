"""Prepend a narrow action column to every wvkbd layout (layout.mobintl.h).

Used from the wvkbd override in killua/home.nix (postPatch). wvkbd has no
real columns: each row is scaled to the full keyboard width by its own total
key width. So the column key in a row of length L gets width COL/(1-COL) * L,
which makes it exactly COL of the keyboard width on *every* row -> a straight
column. Row 1 holds the column buttons (currently just the ✕ Hide key); other
rows get `Pad` (not drawn, not pressable).

Add more buttons by appending to COLUMN_KEYS (one per row from the top).
"""

import re
import sys

COL = 0.06  # column width as a fraction of the keyboard width

# One entry per row from the top; rows past the end get Pad.
# Each is the key body after `{label, shift_label, width, ` -> type + extras.
COLUMN_KEYS = [
    ('"✕"', '"✕"', "Hide, .scheme = 1"),
]

KEY_RE = re.compile(r'^\s*\{\s*"(?:[^"\\]|\\.)*"\s*,\s*"(?:[^"\\]|\\.)*"\s*,\s*([0-9.]+)\s*,\s*(\w+)')
ARRAY_START = re.compile(r"^static struct key keys_\w+\[\] = \{")

path = sys.argv[1]
lines = open(path, encoding="utf-8").read().split("\n")
out, buf = [], []
in_array = False
row = 0
patched_arrays = 0


def flush(terminator):
    global row
    keys = [m for m in (KEY_RE.match(l) for l in buf) if m]
    length = sum(float(m.group(1)) for m in keys)
    if length > 0:
        w = COL / (1 - COL) * length
        if row < len(COLUMN_KEYS):
            lab, slab, rest = COLUMN_KEYS[row]
            out.append(f"  {{{lab}, {slab}, {w:.4f}, {rest}}},")
        else:
            out.append(f'  {{"", "", {w:.4f}, Pad}},')
        row += 1
    out.extend(buf)
    buf.clear()
    out.append(terminator)


for line in lines:
    if not in_array:
        out.append(line)
        if ARRAY_START.match(line):
            in_array, row = True, 0
            patched_arrays += 1
        continue
    m = KEY_RE.match(line)
    if m and m.group(2) == "EndRow":
        flush(line)
    elif m and m.group(2) == "Last":
        flush(line)
    elif line.startswith("};"):
        out.extend(buf)
        buf.clear()
        out.append(line)
        in_array = False
    else:
        if line.strip().startswith("{") and not m:
            sys.exit(f"wvkbd-column: unparsed key line: {line!r}")
        buf.append(line)

if patched_arrays == 0:
    sys.exit("wvkbd-column: no layouts found")
open(path, "w", encoding="utf-8").write("\n".join(out))
print(f"wvkbd-column: patched {patched_arrays} layouts")
