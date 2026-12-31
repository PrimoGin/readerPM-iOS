"""python3 tools/ghep.py ra.png tên tên...: ghép ảnh chụp trong $RPM_OUT thành một tấm. Cần pillow."""
import os, sys
from PIL import Image
box, high = os.environ.get("RPM_OUT", "/tmp/rpm"), 1000
shots = [Image.open(f"{box}/{n}.jpg").convert("RGB") for n in sys.argv[2:]]
shots = [s.resize((int(s.width * high / s.height), high)) for s in shots]
sheet, x = Image.new("RGB", (sum(s.width + 8 for s in shots), high), "#777"), 0
for s in shots:
    sheet.paste(s, (x, 0)); x += s.width + 8
sheet.save(sys.argv[1])
