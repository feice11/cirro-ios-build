#!/usr/bin/env bash
# 用法：publish.sh <这一步的说明> [文件...]
# 把文件传到私有仓库 $SRC_REPO 的 Release（标签 $RELEASE_TAG，草稿以外的预发布），公开仓库不留产物。
# 两个任务会同时调用：先查，没有再建，建失败（另一个任务刚建好）就再查一次。
set -euo pipefail
summary="$1"; shift
repo="$SRC_REPO"; tag="$RELEASE_TAG"
sha=$(git -C src rev-parse HEAD)

# gh 在 404 时也会把错误 JSON 打到标准输出，只认纯数字的 id
digits() { grep -E '^[0-9]+$' || true; }
release_id() { gh api "repos/$repo/releases/tags/$tag" --jq .id 2>/dev/null | digits || true; }

id=$(release_id)
if [ -z "$id" ]; then
  id=$(gh api "repos/$repo/releases" -X POST \
        -f tag_name="$tag" -f target_commitish="$sha" \
        -f name="iOS 构建 #${GITHUB_RUN_NUMBER} · ${sha:0:7}" \
        -F prerelease=true -f body="构建记录：${GITHUB_SERVER_URL}/${GITHUB_REPOSITORY}/actions/runs/${GITHUB_RUN_ID}" \
        2>/dev/null || true)
  created=$(printf '%s' "$id" | python3 -c 'import json,sys
try: print(json.load(sys.stdin).get("id",""))
except Exception: print("")')
  if [ -z "$created" ]; then
    # 只打印 GitHub 返回的错误说明，不含令牌
    echo "建 Release 失败：$(printf '%s' "$id" | head -c 300)"
    sleep 5; created=$(release_id)
  fi
  id="$created"
fi
[ -n "$id" ] || { echo "建不了私有 Release（检查 CIRRO_SRC_TOKEN 的 Contents 读写权限）"; exit 1; }

# 说明里追加这一步的结果
body=$(gh api "repos/$repo/releases/$id" --jq .body)
body="$body"$'\n\n'"- $summary"
if [ -n "${SMOKE_NOTES:-}" ] && [ -f "$SMOKE_NOTES" ]; then
  body="$body"$'\n\n'"$(head -c 100000 "$SMOKE_NOTES")"
fi
printf '%s' "$body" | python3 -c 'import json,sys; print(json.dumps({"body": sys.stdin.read()}))' > /tmp/release-body.json
gh api "repos/$repo/releases/$id" -X PATCH --input /tmp/release-body.json >/dev/null

for f in "$@"; do
  name=$(basename "$f")
  curl -sSf -o /dev/null -X POST \
    -H "Authorization: Bearer $GH_TOKEN" -H "Content-Type: application/octet-stream" \
    --data-binary @"$f" \
    "https://uploads.github.com/repos/$repo/releases/$id/assets?name=$name"
  echo "已上传 $name"
done
echo "私有 Release：$tag"
