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

# 先验证令牌；HTTP 000 是代理抖动，重试；只有 401/403 才是令牌失效
CODE="000"
for i in 1 2 3; do
  CODE="$(curl -sS -o /dev/null -w '%{http_code}' --max-time 25 \
    -H "Authorization: token ${TOKEN}" \
    -H "Accept: application/vnd.github+json" \
    https://api.github.com/user || true)"
  [[ "$CODE" == "200" || "$CODE" == "401" || "$CODE" == "403" ]] && break
  echo "WARN: 令牌校验网络异常（HTTP $CODE），第 ${i} 次重试" >&2
  sleep 5
done
if [[ "$CODE" == "401" || "$CODE" == "403" ]]; then
  echo "FATAL: GitHub 令牌无效（HTTP $CODE），请更新 $TOKEN_FILE" >&2
  exit 1
fi
if [[ "$CODE" != "200" ]]; then
  echo "WARN: 令牌校验未能完成（HTTP $CODE），继续交由 git 重试判断" >&2
fi

# 代理偶发 502，最多重试 3 次（含 5 秒退避），认证失败不重试
git_with_retry() {
  local desc="$1"; shift
  for i in 1 2 3; do
    if "$@"; then return 0; fi
    if [[ $i -lt 3 ]]; then echo "WARN: ${desc} 第 ${i} 次失败，5 秒后重试" >&2; sleep 5; fi
  done
  echo "FATAL: ${desc} 连续 3 次失败" >&2
  return 1
}

if [[ -d "$REPO/.git" ]]; then
  git -C "$REPO" remote set-url origin "https://x-access-token:${TOKEN}@github.com/DY-BB/intel-hub.git"
  git_with_retry "pull --rebase" \
    git -C "$REPO" -c http.version=HTTP/1.1 pull --rebase origin main
  echo "OK: 已更新凭据并拉取最新 main"
else
  git_with_retry "clone" \
    git -c http.version=HTTP/1.1 clone \
      "https://x-access-token:${TOKEN}@github.com/DY-BB/intel-hub.git" "$REPO"
  echo "OK: 已用新令牌完成 clone"
fi
