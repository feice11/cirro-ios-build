#!/usr/bin/env bash
# 用法：quiet.sh <日志文件> <命令...>
# 完整输出只写进日志文件（失败时传到私有 Release），公开日志里只打印出错行，不带源码片段。
set -uo pipefail
log="$1"; shift
mkdir -p "$(dirname "$log")"
"$@" > "$log" 2>&1
status=$?
grep -E '(^| )error(\[E[0-9]+\])?:|^e: |BUILD (SUCCEEDED|FAILED)|\*\* BUILD' "$log" | grep -vE '^\s*\|' | cut -c1-300 | head -40 || true
echo "exit $status"
exit $status
