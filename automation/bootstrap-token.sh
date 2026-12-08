#!/usr/bin/env bash
# intel-hub 云端自举：凭据初始化 + clone/pull
# 令牌保存在 /workspace/.intel-hub-token（权限 600），严禁写入仓库或提交。
set -euo pipefail

REPO="/workspace/intel-hub"
TOKEN_FILE="/workspace/.intel-hub-token"

if [[ ! -f "$TOKEN_FILE" ]]; then
  echo "FATAL: 缺少 $TOKEN_FILE，无法进行 GitHub 认证" >&2
  exit 1
fi

TOKEN="$(tr -d '\r\n ' < "$TOKEN_FILE")"
if [[ -z "$TOKEN" ]]; then
  echo "FATAL: $TOKEN_FILE 为空" >&2
  exit 1
fi

# 先验证令牌，避免用失效令牌反复触发 502/401
CODE="$(curl -sS -o /dev/null -w '%{http_code}' --max-time 30 \
  -H "Authorization: token ${TOKEN}" \
  -H "Accept: application/vnd.github+json" \
  https://api.github.com/user || true)"
if [[ "$CODE" != "200" ]]; then
  echo "FATAL: GitHub 令牌无效（HTTP $CODE），请更新 $TOKEN_FILE" >&2
  exit 1
fi

if [[ -d "$REPO/.git" ]]; then
  git -C "$REPO" remote set-url origin "https://x-access-token:${TOKEN}@github.com/DY-BB/intel-hub.git"
  git -C "$REPO" -c http.version=HTTP/1.1 pull --rebase origin main
  echo "OK: 已更新凭据并拉取最新 main"
else
  git -c http.version=HTTP/1.1 clone \
    "https://x-access-token:${TOKEN}@github.com/DY-BB/intel-hub.git" "$REPO"
  echo "OK: 已用新令牌完成 clone"
fi
