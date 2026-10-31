#!/usr/bin/env bash
# ============================================================
# Emby 反代管理面板（VPS 版）一键安装脚本
# 用法：
#   方式一（GitHub 已上传后）：
#     curl -sSL https://raw.githubusercontent.com/MakkaPakka518/EmbyProxyVps-Pro/refs/heads/main/install.sh | bash
#   方式二（本地文件）：
#     把 install.sh、server.js、server.jsc、core.node、panel.html、updater.js、VERSION 放同一目录，然后：
#     sudo bash install.sh
#   一键卸载：
#     sudo bash install.sh uninstall
#     或 curl -sSL <上面的地址> | bash -s uninstall
#
#   说明：公开版为「薄入口 server.js + V8 字节码 server.jsc + 原生核心 core.node」，
#   必须使用 Node.js v22.23.2（字节码绑定版本），本脚本会自动下载安装固定版本，无需手动装。
#   当前仅支持 x86_64 架构服务器。
# ============================================================
set -e

# ============ 可改配置（按需修改） ============
PORT="${PORT:-3333}"                      # 面板端口（不占用 80/443）
INSTALL_DIR="${INSTALL_DIR:-/opt/emby-proxy}"
SERVICE_NAME="emby-proxy"
# GitHub 发布地址：把下面改成你自己的仓库（上传后一行即可）
GITHUB_RAW="https://raw.githubusercontent.com/MakkaPakka518/EmbyProxyVps-Pro/refs/heads/main"

# 私有仓库可通过环境变量 GITHUB_TOKEN 下载；公开仓库无需令牌。
github_download(){
  local url="$1" out="$2"
  if [ -n "${GITHUB_TOKEN:-}" ]; then
    curl -fsSL --connect-timeout 10 -H "Authorization: Bearer $GITHUB_TOKEN" "$url" -o "$out"
  else
    curl -fsSL --connect-timeout 10 "$url" -o "$out"
  fi
}

# ============ 输出工具 ============
GREEN='\033[0;32m'; YELLOW='\033[1;33m'; RED='\033[0;31m'; NC='\033[0m'
say(){ echo -e "${GREEN}[一键部署]${NC} $1"; }
warn(){ echo -e "${YELLOW}[提示]${NC} $1"; }
die(){ echo -e "${RED}[错误]${NC} $1"; exit 1; }

# ============ 一键卸载 ============
if [ "${1:-}" = "uninstall" ] || [ "${1:-}" = "--uninstall" ]; then
  echo "=============================================="
  echo "  Emby 反代管理面板（VPS 版）一键卸载"
  echo "=============================================="
  [ "$(id -u)" -eq 0 ] || die "请用 root 运行：sudo bash install.sh uninstall"
  if [ ! -f /etc/systemd/system/$SERVICE_NAME.service ] && [ ! -d "$INSTALL_DIR" ]; then
    die "未检测到已安装的面板（无 $SERVICE_NAME 服务 / $INSTALL_DIR 目录），无需卸载"
  fi
  # 确认卸载（无人值守时默认不卸载，避免误删）
  if [ -r /dev/tty ]; then
    printf "  [卸载] 将停止面板并删除 $INSTALL_DIR 全部数据（节点/订阅者/配置）！输入 y 确认: " >/dev/tty
    CONFIRM=""
    IFS= read -r CONFIRM </dev/tty || true
  fi
  if [ "$CONFIRM" != "y" ] && [ "$CONFIRM" != "Y" ]; then
    die "已取消卸载（未输入 y）。面板未做任何改动"
  fi
  echo "  - 停止并禁用 systemd 服务..."
  systemctl stop $SERVICE_NAME >/dev/null 2>&1 || true
  systemctl disable $SERVICE_NAME >/dev/null 2>&1 || true
  echo "  - 删除服务文件..."
  rm -f /etc/systemd/system/$SERVICE_NAME.service
  systemctl daemon-reload
  echo "  - 删除安装目录 $INSTALL_DIR ..."
  rm -rf "$INSTALL_DIR"
  echo ""
  echo "=============================================="
  echo -e "${GREEN}  已卸载完成！${NC}"
  echo "=============================================="
  echo "  面板服务、配置、节点、订阅者数据均已删除。"
  echo "  如需重新安装，直接重跑 install.sh 即可。"
  echo "=============================================="
  exit 0
fi

echo "=============================================="
echo "  Emby 反代管理面板（VPS 版）一键安装"
echo "=============================================="

# ---------- 0. 交互式配置（回车用默认 / 自动随机，无人值守时跳过） ----------
# 端口：直接回车默认 3333
PORT_INPUT=""
if [ -r /dev/tty ]; then
  printf "  [配置] 请输入面板端口（直接回车默认 3333）: " >/dev/tty
  IFS= read -r PORT_INPUT </dev/tty || true
fi
PORT="${PORT_INPUT:-${PORT:-3333}}"
PORT="${PORT// /}"
if ! [[ "$PORT" =~ ^[0-9]+$ ]] || [ "$PORT" -lt 1 ] || [ "$PORT" -gt 65535 ]; then
  die "端口无效：$PORT（应为 1-65535 的数字）"
fi
say "面板端口： $PORT"

# 管理密码：直接回车自动生成随机密码
ADMIN_TOKEN=""
if [ -f "$INSTALL_DIR/data/config.json" ]; then
  warn "检测到已有 config.json，保留现有管理密钥（不重新设置）"
else
  if [ -r /dev/tty ]; then
    printf "  [配置] 请输入面板管理密码（直接回车自动生成随机密码）: " >/dev/tty
    IFS= read -r ADMIN_TOKEN </dev/tty || true
  fi
  if [ -z "$ADMIN_TOKEN" ]; then
    ADMIN_TOKEN=$(openssl rand -hex 16 2>/dev/null || (head -c 16 /dev/urandom | od -An -tx1 | tr -d ' '))
    say "已自动生成随机管理密码"
  fi
fi

# ---------- 1. 检查 root ----------
[ "$(id -u)" -eq 0 ] || die "请用 root 运行：sudo bash install.sh"

# ---------- 2. 固定 Node 版本（字节码绑定 v22.23.2，必须精确匹配） ----------
NODE_VER=22.23.2
ARCH=$(uname -m)
case "$ARCH" in
  x86_64) NODE_ARCH=linux-x64 ;;
  aarch64|arm64) die "当前公开版仅支持 x86_64 架构（aarch64 暂未发布原生核心），请使用 x86_64 服务器" ;;
  *) die "不支持的架构：$ARCH（仅支持 x86_64）" ;;
esac
NODE_BIN=""
if command -v node >/dev/null 2>&1 && [ "$(node -v 2>/dev/null)" = "v$NODE_VER" ]; then
  NODE_BIN=$(command -v node)
  say "检测到匹配版本 Node.js：$NODE_BIN (v$NODE_VER)"
elif [ -x "$INSTALL_DIR/node/bin/node" ] && [ "$("$INSTALL_DIR/node/bin/node" -v 2>/dev/null)" = "v$NODE_VER" ]; then
  NODE_BIN="$INSTALL_DIR/node/bin/node"
  say "使用已安装的固定版本 Node.js：$NODE_BIN"
else
  say "正在下载固定版本 Node.js v$NODE_VER（$NODE_ARCH，约 25MB），请稍候..."
  mkdir -p "$INSTALL_DIR/node" "$INSTALL_DIR/tmp"
  NODE_URL="https://nodejs.org/dist/v$NODE_VER/node-v$NODE_VER-$NODE_ARCH.tar.xz"
  curl -fsSL --connect-timeout 20 -o "$INSTALL_DIR/tmp/node.tar.xz" "$NODE_URL" || die "Node.js 下载失败：$NODE_URL（请检查服务器网络）"
  tar -xJf "$INSTALL_DIR/tmp/node.tar.xz" -C "$INSTALL_DIR/node" --strip-components=1
  rm -f "$INSTALL_DIR/tmp/node.tar.xz"
  NODE_BIN="$INSTALL_DIR/node/bin/node"
  [ -x "$NODE_BIN" ] || die "Node.js 解压失败"
  say "Node.js v$NODE_VER 就绪：$NODE_BIN"
fi
NODE_BIN_DIR=$(dirname "$NODE_BIN")

# ---------- 3. 准备目录与程序文件 ----------
mkdir -p "$INSTALL_DIR/data"
cd "$INSTALL_DIR"

say "正在从 GitHub 拉取最新版程序文件（字节码核心 / 原生核心 / 面板 / 更新器 / 版本）..."
for f in server.js server.jsc core.node panel.html updater.js VERSION; do
  github_download "$GITHUB_RAW/$f" "$f.tmp" || true
done
if [ -s server.js.tmp ] && [ -s server.jsc.tmp ] && [ -s core.node.tmp ] && [ -s panel.html.tmp ] && [ -s updater.js.tmp ] && [ -s VERSION.tmp ]; then
  mv -f server.js.tmp server.js
  mv -f server.jsc.tmp server.jsc
  mv -f core.node.tmp core.node
  mv -f panel.html.tmp panel.html
  mv -f updater.js.tmp updater.js
  mv -f VERSION.tmp VERSION
  say "已更新到最新版（覆盖旧文件，配置与节点数据不受影响）"
else
  rm -f server.js.tmp server.jsc.tmp core.node.tmp panel.html.tmp updater.js.tmp VERSION.tmp
  die "GitHub 下载失败。请检查服务器网络，或把 server.js / server.jsc / core.node / panel.html / updater.js / VERSION 与 install.sh 放在同一目录再运行"
fi
if ! head -c 4 core.node | od -An -tx1 | grep -q '7f 45 4c 46'; then
  die "core.node 不是有效二进制（下载不完整或架构不符）"
fi
say "程序文件就绪：$INSTALL_DIR/server.js + server.jsc + core.node + panel.html + updater.js + VERSION"

# ---------- 3.5 安装运行时依赖 bytenode（字节码加载器） ----------
say "正在安装运行时依赖 bytenode@2.1.0（可能需要 10-30 秒）..."
NPM_BIN="$NODE_BIN_DIR/npm"
if [ -x "$NPM_BIN" ]; then
  ( cd "$INSTALL_DIR" && "$NPM_BIN" install --no-save --no-audit --no-fund bytenode@2.1.0 2>/dev/null )     || ( cd "$INSTALL_DIR" && "$NPM_BIN" install --no-save --no-audit --no-fund bytenode@2.1.0 --registry=https://registry.npmjs.org 2>/dev/null )     || die "bytenode 安装失败（请检查服务器能否访问 npm 仓库，或设置镜像：npm config set registry https://registry.npmmirror.com）"
else
  die "未找到 npm（$NPM_BIN），请检查 Node.js 安装"
fi
if [ ! -d "$INSTALL_DIR/node_modules/bytenode" ]; then
  die "bytenode 校验失败：$INSTALL_DIR/node_modules/bytenode 不存在"
fi
say "依赖 bytenode 就绪"

# ---------- 4. 初始化配置（已存在则保留，可用于升级） ----------
if [ -f data/config.json ]; then
  warn "已有 config.json，保留现有配置（密钥/订阅者/域名不变）"
else
  cat > data/config.json <<EOF
{
  "adminToken": "$ADMIN_TOKEN",
  "adminPass": null,
  "subscribers": [],
  "frontendDomain": "",
  "backendDomain": ""
}
EOF
  echo '[]' > data/routes.json
  say "已写入管理密码并生成 config.json"
fi

# ---------- 5. 注册 systemd 服务 ----------
cat > /etc/systemd/system/emby-proxy.service <<EOF
[Unit]
Description=Emby Proxy Manager (VPS)
After=network.target

[Service]
WorkingDirectory=$INSTALL_DIR
Environment=PORT=$PORT
ExecStart=$NODE_BIN server.js
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF
systemctl daemon-reload
systemctl enable --now emby-proxy >/dev/null 2>&1
sleep 1
say "systemd 服务已注册并启动（开机自启 + 崩溃自动重启）"

# ---------- 6. 验证并输出结果 ----------
# 纯 IPv6 机器没有 127.0.0.1，两种回环都试一遍
HTTP_CODE=$(curl -s -o /dev/null -w '%{http_code}' --noproxy '*' "http://127.0.0.1:$PORT/" 2>/dev/null \
  || curl -s -o /dev/null -w '%{http_code}' --noproxy '*' "http://[::1]:$PORT/" 2>/dev/null || echo 000)
if [ "$HTTP_CODE" = "200" ]; then
  # 优先探测公网 IPv4；没有 IPv4 的机器再探测 IPv6（链尾 || true 防止 set -e 误退出）
  PUBLIC_IP=$(curl -4 -s --noproxy '*' --connect-timeout 5 https://ifconfig.me 2>/dev/null \
    || curl -4 -s --noproxy '*' --connect-timeout 5 https://ip.sb 2>/dev/null \
    || curl -4 -s --noproxy '*' --connect-timeout 5 https://api.ipify.org 2>/dev/null \
    || curl -4 -s --noproxy '*' --connect-timeout 5 https://ipv4.icanhazip.com 2>/dev/null || true)
  if [ -z "$PUBLIC_IP" ]; then
    PUBLIC_IP=$(curl -6 -s --noproxy '*' --connect-timeout 5 https://ifconfig.me 2>/dev/null \
      || curl -6 -s --noproxy '*' --connect-timeout 5 https://api6.ipify.org 2>/dev/null \
      || curl -6 -s --noproxy '*' --connect-timeout 5 https://ipv6.icanhazip.com 2>/dev/null || true)
    if [ -n "$PUBLIC_IP" ]; then
      # IPv6 地址必须带方括号，浏览器才能访问
      PUBLIC_IP="[$PUBLIC_IP]"
    fi
  fi
  # 外网探测全部失败时，退而给本机网卡地址（可能为内网，仅供参考）
  if [ -z "$PUBLIC_IP" ]; then
    LOCAL_IP=$(hostname -I 2>/dev/null | awk '{print $1}')
    if [ -n "$LOCAL_IP" ]; then
      case "$LOCAL_IP" in *:*) PUBLIC_IP="[$LOCAL_IP]";; *) PUBLIC_IP="$LOCAL_IP";; esac
    fi
  fi
  [ -z "$PUBLIC_IP" ] && PUBLIC_IP="你的服务器IP"
  echo ""
  echo "=============================================="
  echo -e "${GREEN}  部署成功！${NC}"
  echo "=============================================="
  echo ""
  echo "  面板地址： http://$PUBLIC_IP:$PORT/"
  if [ -n "$ADMIN_TOKEN" ]; then
    echo "  管理密码： $ADMIN_TOKEN   （请立即记下，登录面板用）"
  else
    echo "  管理密码： 在 $INSTALL_DIR/data/config.json 的 adminToken 字段"
  fi
  echo ""
  echo "  常用命令："
  echo "    重启面板   systemctl restart emby-proxy"
  echo "    查看日志   journalctl -u emby-proxy -f"
  echo ""
  echo "  使用建议：登录面板后先到「账户」里设置网页密码，"
  echo "  并在「反代节点」中添加你的 Emby 节点。"
  echo "=============================================="
else
  die "面板启动异常（HTTP $HTTP_CODE），请执行 journalctl -u emby-proxy -n 30 查看日志"
fi
