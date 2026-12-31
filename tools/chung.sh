# dùng chung cho các lệnh trong tools/
set -u
REPO=PrimoGin/readerPM-iOS; OUT=${RPM_OUT:-/tmp/rpm}; HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd); mkdir -p "$OUT"
# trạng thái một lượt: "completed success" hoặc "in_progress - bước đang chạy"
state() { gh api "repos/$REPO/actions/runs/$1/jobs" -q '.jobs[0]|.status+" "+(.conclusion//"-")+" "+([.steps[]?|select(.status=="in_progress")|.name]|join(","))'; }
