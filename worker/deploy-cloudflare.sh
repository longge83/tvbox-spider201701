#!/usr/bin/env bash
# TVBox Spider · Cloudflare Workers (KV) 一键部署脚本
# 用法：
#   bash deploy-cloudflare.sh                      # 默认将管理密码设为 123456
#   ADMIN_PASSWORD='你的密码' bash deploy-cloudflare.sh   # 自定义管理密码
# 前提：本机已安装 Node.js 22+；首次运行会引导浏览器登录 Cloudflare。
# 提醒：默认密码 123456 仅用于快速上手，部署后请立即到管理台「系统设置 → 修改密码」改掉。

set -euo pipefail
cd "$(dirname "$0")"

KV_NAME="TVBOX_KV"
WORKER_NAME="tvbox-spider"

echo "==> [1/6] 检查 Wrangler"
if ! command -v wrangler >/dev/null 2>&1; then
  npm install -g wrangler@latest --registry=https://registry.npmjs.org
fi
wrangler --version

echo "==> [2/6] 检查 Cloudflare 登录状态"
if ! wrangler whoami >/dev/null 2>&1; then
  echo "未登录，即将打开浏览器进行 Cloudflare 授权 ..."
  wrangler login
fi
wrangler whoami | head -12

echo "==> [3/6] 检查 KV 命名空间：$KV_NAME"
if grep -q 'REPLACE_WITH_YOUR_KV_NAMESPACE_ID' wrangler.toml; then
  echo "KV ID 未填写，正在创建命名空间 ..."
  KV_OUT=$(wrangler kv namespace create "$KV_NAME" 2>&1 | tee /dev/stderr)
  KV_ID=$(printf '%s' "$KV_OUT" | grep -oE 'id = "[a-f0-9]{32}"' | head -1 | grep -oE '[a-f0-9]{32}' || true)
  if [ -z "$KV_ID" ]; then
    echo "错误：未能解析 KV namespace id，请手动填入 wrangler.toml" >&2
    exit 1
  fi
  node -e '
  const fs=require("fs"); const id=process.argv[1];
  let s=fs.readFileSync("wrangler.toml","utf8");
  s=s.replace(/^id\s*=\s*"REPLACE_WITH_YOUR_KV_NAMESPACE_ID"$/m, "id = \"" + id + "\"");
  fs.writeFileSync("wrangler.toml", s);
  ' "$KV_ID"
  echo "已写入 KV ID = $KV_ID"
else
  echo "使用 wrangler.toml 中已有的 KV 命名空间"
fi

echo "==> [4/6] 设置管理密码 ADMIN_PASSWORD"
ADMIN_PW="${ADMIN_PASSWORD:-123456}"
printf '%s' "$ADMIN_PW" | wrangler secret put ADMIN_PASSWORD
echo "管理密码已设为：${ADMIN_PW}（可用 ADMIN_PASSWORD='新密码' 覆盖；部署后建议立即到管理台改密）"

echo "==> [5/6] 同步样式并部署 Worker"
DEPLOY_OUT=$(node sync-assets.mjs && wrangler deploy 2>&1 | tee /dev/stderr)
URL=$(printf '%s' "$DEPLOY_OUT" | grep -oE "https://${WORKER_NAME}\.[a-zA-Z0-9-]+\.workers\.dev" | head -1 || true)

echo "==> [6/6] 验证 /health"
for u in "https://tv.dycxy.top/health" "$URL/health"; do
  if [ -n "$u" ] && [ "$u" != "/health" ]; then
    echo "检测 $u ..."
    curl -fsS --max-time 20 "$u" && echo "" && break
  fi
done

echo ""
echo "==================== 部署完成 ===================="
echo "管理台：https://tv.dycxy.top"
echo "备用地址：$URL"
echo "默认管理密码：${ADMIN_PW}（建议登录后立即修改）"
echo "查看实时日志（排错用）：wrangler tail"
echo "=================================================="
