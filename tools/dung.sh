#!/bin/bash
# tools/dung.sh [giây]: chờ lượt dựng mới nhất
. "$(dirname "$0")/chung.sh"
end=$(( $(date +%s) + ${1:-540} )); id=$(gh api "repos/$REPO/actions/workflows/build.yml/runs?per_page=1" -q '.workflow_runs[0].id')
while s=$(state $id); [[ "$s" != completed* ]] && [ $(date +%s) -lt $end ]; do sleep 20; done
echo "$id $s"
