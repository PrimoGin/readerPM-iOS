#!/bin/bash
# tools/xem.sh [lượt]: in kết quả một lượt thử hay dựng, tách ảnh chụp ra $RPM_OUT
. "$(dirname "$0")/chung.sh"
id=${1:-$(cat "$OUT/xong")}; echo "$id $(state $id)"
job=$(gh api "repos/$REPO/actions/runs/$id/jobs" -q '.jobs[0].id')
gh api "repos/$REPO/actions/jobs/$job/logs" | sed 's/^[^ ]* //; s#/Users/runner/work/readerPM-iOS/readerPM-iOS/##g' > "$OUT/log"
grep -aE "^BAM|error: |^HỎNG|^ĐẠT|app đã thoát" "$OUT/log" | grep -v "36;1m" | cut -c1-420 | sort -u
python3 - "$OUT" <<'P'
import base64, re, sys
out, names = sys.argv[1], []
for l in open(out + "/log", errors="ignore"):
    m = re.match(r"ANH ([\w-]+) (\S+)$", l)
    if m: open(f"{out}/{m[1]}.jpg", "wb").write(base64.b64decode(m[2])); names.append(m[1])
print("Ảnh:", " ".join(names) or "không có")
P
