#!/bin/bash
# tools/thu.sh "bài|bài" [giây]: gọi bài thử ở cả hai loại máy, chờ máy nào xong trước. "" là chờ tiếp lượt đã gọi.
. "$(dirname "$0")/chung.sh"
end=$(( $(date +%s) + ${2:-540} ))
if [ -n "${1:-}" ]; then
  branch=$(git -C "$HERE" rev-parse --abbrev-ref HEAD); : > "$OUT/thu"
  [ "$(git -C "$HERE" rev-parse HEAD)" = "$(git -C "$HERE" ls-remote origin "refs/heads/$branch" | cut -f1)" ] || { echo "Nhánh $branch chưa đẩy lên GitHub"; exit 1; }
  for m in ${MAY:-macos-15-intel macos-15}; do gh api -X POST "repos/$REPO/actions/workflows/thu.yml/dispatches" -f ref="$branch" -f "inputs[may]=$m" -f "inputs[bai]=$1" >/dev/null || exit 1; done
  sleep 8
  gh api "repos/$REPO/actions/workflows/thu.yml/runs?event=workflow_dispatch&per_page=$(wc -w <<<"${MAY:-macos-15-intel macos-15}")" -q '.workflow_runs[].id' > "$OUT/thu"
fi
while :; do
  open=0
  for i in $(cat "$OUT/thu"); do s=$(state $i); case "$s" in "completed success"*|"completed failure"*) echo $i > "$OUT/xong"; echo "$i $s"; exit;; completed*) ;; *) open=1;; esac; done
  [ $open = 1 ] && [ $(date +%s) -lt $end ] || break
  sleep 20
done
for i in $(cat "$OUT/thu"); do echo "$i $(state $i)"; done
[ $open = 1 ] || echo "Mọi lượt bị huỷ (thường vì GitHub hết máy): gọi lại."
