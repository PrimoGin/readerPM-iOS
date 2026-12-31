"""Soi cú pháp mọi file Swift bằng tree-sitter (không phải trình biên dịch: không biết sai kiểu, thiếu tham số)."""
import glob, os, sys
import tree_sitter_swift as ts
from tree_sitter import Language, Parser

os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
# Chỗ tree-sitter báo nhầm, mã vẫn dịch được: (file, chữ ở chỗ báo).
KNOWN = {("Sources/SelfTest.swift", b""), ("Sources/Telegram/TelegramModel.swift", b"()"), ("Sources/Tools/SpeedScreen.swift", b"withAnimation")}
parser, bad, files = Parser(Language(ts.language())), 0, sorted(glob.glob("Sources/**/*.swift", recursive=True) + glob.glob("UITests/**/*.swift", recursive=True))
for f in files:
    b = open(f, "rb").read()
    found, stack = [], [parser.parse(b).root_node]
    while stack:
        n = stack.pop()
        if n.type == "ERROR" or n.is_missing: found.append((n.start_point[0] + 1, b[n.start_byte:n.end_byte][:60]))
        stack += n.children
    known = [x for x in found if (f, x[1]) in KNOWN][:1]
    for line, text in sorted(found):
        if (line, text) in known: continue
        bad += 1
        print(f"{f}:{line}: {text.decode(errors='replace')}")
print(f"Sai {bad} chỗ" if bad else f"Đạt, {len(files)} file")
sys.exit(bad > 0)
