#!/usr/bin/env bash
# 一键部署 Rajan 网站到生产服务器
#   本地改完代码后运行： ./deploy.sh
#
# 工作内容：
#   1) rsync 把本地代码同步到服务器 /opt/rajan（排除 .venv/.git/缓存）
#   2) 在服务器用项目 venv 安装/更新依赖
#   3) 重启 systemd 服务（gunicorn）
#   4) 公网 HTTPS 探活验证
set -euo pipefail

# ---- 配置（如有变动改这里）----
SERVER="root@23.27.97.42"
REMOTE_DIR="/opt/rajan"
SERVICE="rajan"
DOMAIN="https://rajaratnam-advisory.com/"
# --------------------------------

cd "$(dirname "$0")"
echo "==> [1/4] 同步代码到 ${SERVER}:${REMOTE_DIR}"
rsync -az --delete \
  --exclude '.venv/' --exclude '.git/' --exclude '__pycache__/' \
  --exclude '*.pyc' --exclude '.DS_Store' \
  -e ssh ./ "${SERVER}:${REMOTE_DIR}/"

echo "==> [2/4] 更新依赖 & 修正属主"
ssh "${SERVER}" bash -s <<EOF
set -e
cd ${REMOTE_DIR}
# venv 不存在则创建（首次），存在则复用
[ -x .venv/bin/python ] || python3 -m venv .venv
.venv/bin/pip install --quiet --upgrade pip
.venv/bin/pip install --quiet -r requirements.txt gunicorn
chown -R www-data:www-data ${REMOTE_DIR}
EOF

echo "==> [3/4] 重启服务 ${SERVICE}"
ssh "${SERVER}" "systemctl restart ${SERVICE} && sleep 2 && systemctl is-active ${SERVICE}"

echo "==> [4/4] 公网探活"
code=$(curl -s -o /dev/null -w "%{http_code}" --max-time 20 "${DOMAIN}" || echo "000")
if [ "$code" = "200" ]; then
  echo "✅ 部署成功：${DOMAIN} 返回 HTTP 200"
else
  echo "⚠️  部署完成但探活返回 HTTP ${code}，请检查： ssh ${SERVER} 'journalctl -u ${SERVICE} -n 50'"
  exit 1
fi
