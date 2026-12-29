
import os, glob
from PIL import Image
os.chdir("/workspace/neo-royale-godot/design/references")
for p in sorted(glob.glob("*")):
    b = open(p, "rb").read(16)
    magic = b[:3] == b"\xff\xd8\xff" or b[:8] == b"\x89PNG\r\n\x1a\n" or (b[:4] == b"RIFF" and b[8:12] == b"WEBP")
    html = b.lstrip()[:1] == b"<"
    try:
        im = Image.open(p); fmt = im.format; im.verify()
        im = Image.open(p); im.load()
        ok = fmt in ("JPEG", "PNG", "WEBP") and im.size[0] >= 500 and magic and not html
        print(f"{p}\t{fmt}\t{im.size[0]}x{im.size[1]}\t{os.path.getsize(p)}B\tmagic={magic}\thtml={html}\t{'OK' if ok else 'INVALID'}")
    except Exception as e:
        print(p, "ERROR", e)
