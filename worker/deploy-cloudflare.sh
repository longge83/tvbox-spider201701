#!/usr/bin/env bash
# TVBox Spider · Cloudflare Workers (D1) 一键部署脚本
# 用法：
#   bash deploy-cloudflare.sh                      # 默认将管理密码设为 123456
#   ADMIN_PASSWORD='你的密码' bash deploy-cloudflare.sh   # 自定义管理密码
# 前提：本机已安装 Node.js 22+；首次运行会引导浏览器登录 Cloudflare。
# 提醒：默认密码 123456 仅用于快速上手，部署后请立即到管理台「系统设置 → 修改密码」改掉。

set -euo pipefail
cd "$(dirname "$0")"

DB_NAME="tvbox-spider"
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

echo "==> [3/6] 创建或复用 D1 数据库：$DB_NAME"
DB_ID=$(wrangler d1 list --json | node -e '
let s="";process.stdin.on("data",d=>s+=d).on("end",()=>{
  try {
    let a=JSON.parse(s);
    if (a && !Array.isArray(a)) a = a.result || a.data || [];
    const x = (Array.isArray(a) ? a : []).find(z => z.name === "tvbox-spider");
    if (x) process.stdout.write(x.uuid || x.id || "");
  } catch(e) {}
})')
if [ -z "$DB_ID" ]; then
  echo "D1 不存在，正在创建（亚太区域）..."
  wrangler d1 create "$DB_NAME" --location apac
  DB_ID=$(wrangler d1 list --json | node -e '
  let s="";process.stdin.on("data",d=>s+=d).on("end",()=>{
    try {
      let a=JSON.parse(s);
      if (a && !Array.isArray(a)) a = a.result || a.data || [];
      const x = (Array.isArray(a) ? a : []).find(z => z.name === "tvbox-spider");
      if (x) process.stdout.write(x.uuid || x.id || "");
    } catch(e) {}
  })')
fi
if [ -z "$DB_ID" ]; then
  echo "错误：未能获取 D1 database_id，请手动执行 wrangler d1 list --json 检查" >&2
  exit 1
fi
echo "D1 database_id = $DB_ID"

# 写回 wrangler.toml（只替换 database_id 一行，保留其余配置）
node -e '
const fs=require("fs"); const id=process.argv[1];
let s=fs.readFileSync("wrangler.toml","utf8");
if (!/^\[\[d1_databases\]\]/m.test(s)) { console.error("wrangler.toml 缺少 [[d1_databases]] 配置"); process.exit(1); }
s=s.replace(/^database_id\s*=\s*".*"$/m, "database_id = \"" + id + "\"");
fs.writeFileSync("wrangler.toml", s);
' "$DB_ID"

echo "==> [4/6] 初始化 D1 表结构"
wrangler d1 execute "$DB_NAME" --file=schema/d1.sql --remote --yes

echo "==> [5/6] 设置管理密码 ADMIN_PASSWORD"
ADMIN_PW="${ADMIN_PASSWORD:-123456}"
printf '%s' "$ADMIN_PW" | wrangler secret put ADMIN_PASSWORD
echo "管理密码已设为：${ADMIN_PW}（可用 ADMIN_PASSWORD='新密码' 覆盖；部署后建议立即到管理台改密）"

echo "==> [6/6] 同步样式并部署 Worker"
DEPLOY_OUT=$(node sync-assets.mjs && wrangler deploy 2>&1 | tee /dev/stderr)
URL=$(printf '%s' "$DEPLOY_OUT" | grep -oE "https://${WORKER_NAME}\.[a-zA-Z0-9-]+\.workers\.dev" | head -1 || true)

echo ""
echo "==================== 部署完成 ===================="
if [ -n "$URL" ]; then
  echo "管理台 / 订阅入口：$URL"
  echo "健康检查：$URL/health"
  echo "正在验证 /health ..."
  curl -fsS --max-time 20 "$URL/health" && echo ""
else
  echo "未从部署日志解析出 workers.dev 地址，请查看上方 wrangler deploy 输出"
fi
echo ""
echo "查看实时日志（含未设密码时的随机初始密码）：wrangler tail"
echo "绑定自定义域名：Cloudflare 控制台 → Workers & Pages → $WORKER_NAME → Settings → Triggers → Custom Domains"
echo "=================================================="
