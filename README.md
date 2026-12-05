# Emby 反代管理面板（VPS 公开部署版）

> 自托管的 Emby 反向代理面板。Node 实现，不占用 80/443 端口，支持前端登录域名与后端推流域名分离、多节点多线路、订阅者只读访问、IPv6/IPv4 优先、节点自动保活、IP 访问控制等。
>
> **本仓库为公开部署版**：`server.js` 为薄入口 + `server.jsc`（V8 字节码）+ `core.node`（原生核心），三重代码保护，源码不可阅读、不可修改；需要源码/二开请走私有渠道。

### v2.3.2 更新

- 同步 TG Persona 2.9.8 保活协议：新增 8 套真实客户端身份模板（SenPlayer / EPlayerX / Forward / Rex / Hills / Yamby / CapyPlayer / Lenna）与真机设备库，按客户端校验 Device 代号与 Hills Android 版本锁。
- PlaybackInfo 补 `DeviceProfile` 与 DirectPlay/DirectStream/Transcoding 能力声明；三件套按 client 分流：SenPlayer 长查询、Hills 完整 auth query、其余客户端不带 query。
- 会话体补 `PlaybackStartTimeTicks`、音字幕轨、`VolumeLevel=100`、`IsMuted=false`、`RepeatMode=RepeatNone`；心跳改为 10 秒计划，支持起播缓冲、偶发丢拍、严格单调。
- 结尾动作支持保留进度 / 标记看完 / 清除记录 / 随机；新增总观看时间段与 Capabilities 独立调度，不取流、不发三件套。
- 节点面板新增保活身份模板、真机设备选择、拉流上限、时长范围、结尾动作与 App 时间段配置；旧版多模板配置继续兼容。

### v2.3.1 更新

- 下载伪装改为 `/videos/{id}/original.{ext}`：按 PlaybackInfo 缓存真实容器后缀，保留原始 `Content-Length`，补 `Content-Disposition: attachment`，离线下载器可按完整文件落盘，不再中途截断。
- 自动保活与下载伴随观看统一为 SenPlayer 6.4.1 完整身份：`Token` + `Emby UserId` 不丢失，`PlaybackInfo` 使用真实参数，优先原始直链与开放式 `Range`，`Sessions/Playing` 使用真实长查询，`DirectPlay` 上报。
- 下载伴随观看在完成或断连后上报 `Stopped` 并清除播放记录，不污染真实观看历史。

### v2.3.0 更新

- 修复客户端退出后上游仍拉流，增加背压与 5 分钟停滞保护。
- 媒体 JSON / 302 默认经 VPS 中转；每个节点可关闭后改为客户端直连。
- 修复完整媒体 URL 多余斜杠、302 循环、相对跳转、重复 Location、CL+TE 冲突、非法 `%` 与签名路径。
- 未知媒体域名不接收 Emby 鉴权头或 Cookie；媒体源按节点隔离并限额过期。
- 深绿青柠 / 米白绿双主题，单一主题入口；前后端配置移到页面底部并默认收起。
- 新增版本显示、自动检查与面板一键更新；更新前备份并校验 `server.jsc`、`core.node` 等加密发布文件。

> 仓库保持私有时，一键检查/更新需要在 systemd 服务中提供只读 `GITHUB_TOKEN`；仓库公开后无需令牌。不要把令牌写进源码或面板。

---

## 部署

### 方式一：一键脚本（推荐）

把 `install.sh`、`server.js`、`server.jsc`、`core.node`、`panel.html`、`updater.js`、`VERSION` 七个文件放同一目录，然后：

```bash
sudo bash install.sh
```

（GitHub 仓库上传后，也可以一行搞定，无需下载文件：）

```bash
curl -sSL https://raw.githubusercontent.com/MakkaPakka518/EmbyProxyVps-Pro/refs/heads/main/install.sh | bash
```

脚本自动完成全部步骤：**下载并安装固定版本 Node.js v22.23.2**（字节码绑定该版本，脚本自动装，无需手动安装）→ 安装 bytenode@2.1.0 依赖 → 下载程序文件 → 生成管理密钥 → 初始化配置 → 注册 systemd（开机自启 + 崩溃自动重启）→ 验证面板 → 输出面板地址和管理密码。

> 环境要求：**x86_64**（amd64）架构的 Linux 服务器（Debian/Ubuntu/CentOS 等均可）；ARM 服务器暂不支持。

跑完记下输出的**面板地址**和**管理密码**，浏览器打开 `http://服务器IP:端口/` 输入密码即可登录。已安装过再跑一遍会保留原有配置，可当升级用。

#### 一键卸载

不想用了，同样一条命令卸载干净（停止服务、删除 systemd 托管、删除全部配置/节点/订阅者数据）：

```bash
sudo bash install.sh uninstall
```

（也可以不下载文件直接卸载：`curl -sSL https://raw.githubusercontent.com/MakkaPakka518/EmbyProxyVps-Pro/refs/heads/main/install.sh | bash -s uninstall`）

执行后会先问一句确认，输入 `y` 回车才真正删除，误输入或回车直接取消，不会动任何东西。卸载后想重装，再跑一次安装命令即可。

### 方式二：手动部署（可选）

不想用脚本的话，按下面四步手动来。

#### 环境要求

Node.js v22.23.2（安装脚本自动下载，字节码绑定该版本）；需 `npm install bytenode@2.1.0`（安装脚本自动完成）。

### 第一步：建目录、放文件

```bash
mkdir -p /opt/emby-proxy/data
```

把 `server.js`、`server.jsc`、`core.node`、`panel.html`、`updater.js`、`VERSION` 上传到 `/opt/emby-proxy/`（宝塔文件上传 / scp 均可），并准备 Node.js 与依赖：

```bash
cd /opt/emby-proxy
curl -fsSL -o node.tar.xz https://nodejs.org/dist/v22.23.2/node-v22.23.2-linux-x64.tar.xz
tar -xJf node.tar.xz -C /opt/emby-proxy/node --strip-components=1 && rm node.tar.xz
./node/bin/npm install --no-save --no-audit --no-fund bytenode@2.1.0
```

### 第二步：初始化配置

```bash
cat > /opt/emby-proxy/data/config.json <<'EOF'
{
  "adminToken": "换成你自己的密钥",
  "adminPass": null,
  "subscribers": [],
  "frontendDomain": "",
  "backendDomain": ""
}
EOF
echo '[]' > /opt/emby-proxy/data/routes.json
```

（`adminToken` 改成你自己的密钥，它就是以后登录面板的管理员密钥）

### 第三步：注册 systemd 服务

先取 node 真实路径（填到下面 `ExecStart=` 后面）：

```bash
which node
```

然后执行（`ExecStart` 用刚才 `which node` 的输出替换）：

```bash
cat > /etc/systemd/system/emby-proxy.service <<'EOF'
[Unit]
Description=Emby Proxy Manager (VPS)
After=network.target

[Service]
WorkingDirectory=/opt/emby-proxy
ExecStart=/usr/bin/node server.js
Restart=always
RestartSec=3

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable --now emby-proxy
```

确认启动成功：

```bash
systemctl status emby-proxy
```

看到 `active (running)` 即成功；`failed` 见下方排查表。

### 第四步：验证

```bash
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:3333/          # 输出 200 即面板已启动
```

再试登录：

```bash
curl -s -X POST http://127.0.0.1:3333/api/login \
  -H 'Content-Type: application/json' \
  -d '{"token":"你第二步设置的密钥"}'
```

返回 `{"success":true,"role":"admin"}` 就全通了，浏览器打开 `http://你的服务器IP:3333/` 就能进面板。

---

### 常见问题排查（部署必看）

**Q: 服务启动失败（`failed`）？**  
先看日志，日志会告诉你真实原因：

```bash
journalctl -u emby-proxy -n 30 --no-pager
```

常见报错对照：

| 日志关键字 | 原因 | 解决 |
| --- | --- | --- |
| `Error: Cannot find module '/opt/emby-proxy/server.js'` | 文件没传上去或放错目录 | `ls /opt/emby-proxy/` 确认两个文件都在 |
| `Error: Cannot find module 'config'` / 找不到 data | `WorkingDirectory` 或 data 目录不对 | 确认 `data/` 在 `/opt/emby-proxy/` 里 |
| `listen EADDRINUSE` | 3333 端口被别的程序占了 | 换端口：改 `server.js` 顶部 `PORT` 后重启 |
| `spawn node ENOENT` / `node: not found` | ExecStart 里 node 路径填错 | 按上面 `which node` 重新填 |

**Q: 怎么重启 / 停止 / 看日志？**（以后改配置都会用到）

```bash
systemctl restart emby-proxy      # 重启（改配置/换文件后必须用它，别用 nohup）
systemctl stop emby-proxy         # 停止
systemctl status emby-proxy       # 看状态
journalctl -u emby-proxy -f       # 实时滚动的日志（Ctrl+C 退出）
```

**Q: 不想用 systemd，就想简单跑一下？**  
临时调试可以（关了终端就没了，不适合长期用）：

```bash
cd /opt/emby-proxy && nohup node server.js > /tmp/emby-proxy.log 2>&1 &
```

---

## 管理面板使用

浏览器打开 `http://你的IP:3333/`，输入管理员密钥登录。

### 添加反代节点

点击「添加节点」：

| 字段 | 说明 |
| --- | --- |
| 节点备注 | 可选，便于识别 |
| 短路径前缀 | 访问路径，如 `emby` → `http://IP:3333/emby/**` 反代到目标 |
| 模式 | `保守（抹除IP）` 透传 / `严格（透传IP）` / `兼容（双重透传）` / `强力（防403）` |
| 伪装设备请求头 | 开：把该节点请求伪装成指定 Emby 客户端（见下方「伪装设备请求头」） |
| 节点图标 | 可选。内置 TFEL 图标库（528 个），可在搜索框按名称过滤，点击选中（再次点击取消） |
| 线路地址 | 主线路必填，可动态添加多条备用线路（逗号合并，自动故障切换） |
| 图片缓存 | 开：静态图片走缓存 |
| 媒体 302 经 VPS 中转 | 默认开启；关闭后播放器直连外部媒体源，可节省 VPS 流量 |

保存后节点卡片会**自动开始测速**，展示最佳线路延迟（如 `32ms`），点击延迟徽章可重新测速。节点卡片默认不显示源站地址，点击「点击查看」才展开；**订阅者登录后看不到源站地址**（显示"仅管理员可见"），也无法发起测速。

### 前后端分离设置（关键）

- **前端域名**：Emby 前端登录域名（例如 `emby.example.com`）
- **后端域名**：后端推流域名（例如 `stream.example.com`，可留空）

只需把**前端域名**加到反代节点。默认开启「媒体 302 经 VPS 中转」时，媒体 JSON 地址和媒体 302 都使用完整源站 URL 经 VPS 回源；节点可关闭中转，让播放器直接访问外部媒体源。中转会消耗 VPS 的 RX/TX，直连则要求客户端能访问源站。

媒体源按节点隔离并限额过期；自动识别的第三方媒体域名不会收到客户端 Emby 鉴权头和 Cookie，需要鉴权头的后端请显式填写「后端域名」。文件名括号、`%20/%2F/%3F` 与签名参数会原样保留。

### IPv6 / IPv4 优先设置

- **全局（反代配置卡）**：`自动`（跟随系统默认）/ `全局优先 IPv6` / `全局优先 IPv4`，保存后立即生效，影响所有节点的转发与测速。
- **单节点（添加/编辑节点）**：`跟随全局` / `本节点优先 IPv6` / `本节点优先 IPv4`，可单独覆盖全局设置，适合个别线路只有 IPv4（或 IPv6）的场景。
- 节点优先级只对 `http://` 目标生效（`https://` 涉及证书校验不能换连接 IP）；指定地址族连不上时**自动回退**到另一族，不会导致节点不可用。
- 面板服务本身双栈监听（IPv4 + IPv6），纯 IPv4、纯 IPv6、双栈机器都能打开面板；一键脚本自动检测公网地址并输出可直接访问的链接（IPv6 地址自动带 `[]`）。

### 节点自动保活（可选）

编辑节点 → 「自动保活」区域可开启（每个节点独立配置，互不影响）：

| 配置项 | 说明 |
| --- | --- |
| 自动保活（开关） | 打开后该节点按设定间隔自动执行保活 |
| 保活间隔（天，可填小数） | 默认 3 天 |
| 上游 API Key | 可选，优先于账号密码 |
| 保活账号 + 密码 | 可选，节点专用凭据 |

节点卡片上的「保活」按钮可立即执行一次并逐步骤查看结果；未配置凭据时执行连通性检查。节点卡片显示保活状态（开启间隔 / 最近一次结果）。订阅用户看不到节点凭据（接口已脱敏）。

### 消息通知（Bark · iOS 系统通知）

节点**自动保活**每次执行成功 / 失败可以直接推送到 **iPhone 系统通知栏**（免费、开源、无需开发者账号、不占后台）。

**第一步：装 Bark App**
App Store 搜索「Bark」（认准 **Finb** 出品，图标为蓝底白色推送箭头），或直接点：
`https://apps.apple.com/cn/app/bark-%E7%BB%99%E4%BD%A0%E7%9A%84%E6%89%8B%E6%9C%BA%E5%8F%91%E6%8E%A8%E9%80%81/id1403753865`

**第二步：拿设备 Key**
打开 Bark App，首页会显示一串地址，形如 `https://api.day.app/xxxxxxxx` —— 最后 4 位字母数字（`xxxxxxxx`）就是你的**设备 Key**。

**第三步：填进面板**
面板 → **「通知设置（Bark · iOS 系统通知）」卡片**（独立卡片、默认展开，在反代配置上方）：

| 配置项 | 说明 |
| --- | --- |
| Bark Key | 第二步拿到的 Key（形如 `xxxxxxxx`） |
| 服务地址 | 默认 `https://api.day.app`，自建 Bark 服务器才改 |
| 通知级别 | `active`（默认响铃）/ `timeSensitive`（时效）/ `critical`（紧急）/ `passive`（静默） |
| 启用 Bark 通知 | 打开 |

填完点「**保存通知设置**」。

**第四步：验证**
- 点「**测试 Bark 通知**」→ 手机**立刻**收到「测试通知：面板通知渠道正常 ✓」
- 点「**60 秒后测试通知**」→ **60 秒后**收到「文本测试成功 ✓」

收到即配置成功。
> v1.5.1 修复：保活/伪装不再使用 `emby-keepalive` 设备标识（避免上游识别为保活），改用节点固定 DeviceId / 随机 UUID。
> v1.5.3 修复（身份名牌审计）：保活与下载伴随会话的 `PlaySessionId` 不再使用 `bemby-` 前缀（伪装脚本名牌），全部改用随机 UUID；测速接口 UA 不再包含 `EmbyProxyPing`（暴露反代面板探测），改为普通 Safari UA。发往 Emby 源站的所有请求身份与真实播放器形态一致。

### IP 访问控制（白名单 / 黑名单 / 国家封锁）

账户弹窗 → **IP 访问控制** 区域（管理员可见）：

- **模式**：关闭 / 白名单（仅命中放行）/ 黑名单（命中跳转）
- **IP 列表**：每行一个 IP 或 CIDR 网段（如 `1.2.3.4`、`5.6.7.0/24`），支持 IPv4/IPv6
- **国家列表**：每行一个 ISO 两位国家码（如 `US`、`RU`、`CN`）；需反代层（nginx/caddy/CF）透传 `cf-ipcountry`/`x-country` 头才生效
- **跳转网址**：被拦截时 302 跳转；留空显示「你的 IP 已被禁用」页
- **拦截范围**：面板、节点反代链接、WebSocket 统一生效（`/api/*`、`/entry`、`/catch` 等系统保留路径永不拦截）

**管理员逃生入口 `/entry`**：访问 `http://服务器IP:端口/entry`，输入管理员密钥（`data/config.json` 的 `adminToken`）解锁；登录成功当前 IP **自动加入最高白名单**，任何模式下放行；最高白名单可在账户弹窗与 /entry 就地增删。**无 cookie 逃生**：面板登录不构成 IP 逃生，不在名单内一律拦截，只能通过 /entry 恢复。

### 其他功能

- **订阅者**：添加订阅密钥后，订阅者登录只能访问面板中启用的反代（只读），无法管理配置、无法查看节点源站地址。
- **测速**：对节点执行连通性探测显示延迟（仅管理员），点击徽章可重测。
- **清理缓存 / 导入导出备份**：管理面板常用操作。
- **统计**：按节点查看每日播放点火次数，图表区展示 7 天趋势与今日各节点柱状图（Chart.js，不可用时自动降级为数字）。
- **深色模式**：顶栏切换，自动记忆。
- **账户**：修改网页登录密码、查看角色。

---

## API 速查

```
POST /api/login            {"token":"..."}        登录
POST /api/logout           —                      登出
GET  /api/me               —                      当前角色
POST /api/account          {"password":"..."}     设置/修改网页密码（空串清除）
GET  /api/routes           —                      节点列表（订阅者视角 target 打码为 "***"）
POST /api/routes           {prefix,target,mode,cache_img,icon,v6}   新增/更新（v6: auto|v6|v4）
DELETE /api/routes         ?prefix=...            删除
POST /api/routes/reorder   {items:[{prefix,sort_order}]}    排序
GET  /api/routes/export    —                      导出备份
POST /api/routes/import    (body=导出备份内容)     导入备份
GET/POST /api/subscribers  — / {"action":"add"|"del","password":"..."}
GET/POST /api/config       — 前后端域名、networkPreference(auto|v6|v4)
GET  /api/analytics        —                      播放统计（含 trend：过去 7 天）
GET  /api/ping-node        ?url=...               节点测速（仅管理员）
POST /api/purge-cache      —                      清理缓存
```

---

## 常用运维

重启 / 停止 / 看日志等常用命令都在上文"常见问题排查"的表里，不再重复。

- **改端口**：编辑 `server.js` 顶部 `PORT` 常量后 `systemctl restart emby-proxy`
- **改密钥**：编辑 `data/config.json` 的 `adminToken` 后重启
- **升级版本（推荐）**：管理员登录后在顶部「系统更新」卡片检查并一键更新。更新器固定 GitHub 提交、校验字节码/原生核心，先备份当前发布文件再替换；`data/` 不动。
- **手动升级**：覆盖 `server.js`、`server.jsc`、`core.node`、`panel.html`、`updater.js`、`VERSION` 后执行 `systemctl restart emby-proxy`。

---

## 本地自测（可选）

`test-upstream.js` 是一个模拟 Emby 源站（端口 8096），返回含 `MediaSources` 的 JSON 用于验证 URL 改写：

```bash
cd /opt/emby-proxy && node test-upstream.js &
```

在面板加节点 `prefix=test2, target=http://127.0.0.1:8096`，然后：

```bash
curl -s 'http://127.0.0.1:3333/test2/Items/123/PlaybackInfo' | head -c 500
```

看到 JSON 中的 `http://你的IP:3333/test2/...`（同源简洁形式）或 `http://你的IP:3333/test2/http://后端域名/...`（绝对回源形式）即改写生效。

---

## 常见问题

**Q: 为什么顶栏账户按钮点了没反应？**  
A: 旧版 UI 的弹窗被 `display:none !important` 的 class 压制，点击永远无法弹出。本版已修复（弹窗由 `style.display` 直接控制）。

**Q: 订阅者能看到源站地址吗？**  
A: 不能。后端对订阅者角色的 `/api/routes` 响应中 `target` 一律打码为 `***`，前端显示"仅管理员可见"；且测速接口 `/api/ping-node` 仅管理员可用，订阅者无法探测任意 URL。

**Q: 节点图标库哪里来的？图标加载不出来？**  
A: 图标库数据（528 个图标名称与地址）已内嵌在 `panel.html` 中，图标 PNG 由 `emby-icon.vercel.app` 托管。该站点不可达时卡片会回退为默认图标，不影响其他功能；可自行修改 `panel.html` 里的 `ICONS_DATA` 以替换图标源。

**Q: 节点卡片显示"离线"但 Emby 能访问？**  
A: 面板只对目标地址发起 `HEAD` 请求测连通性，某些源站不支持 HEAD 会误报。点击徽章重测，或直接访问入口验证。

**Q: 统计图不显示？**  
A: 统计图依赖 Chart.js CDN（jsdelivr）。加载失败时自动降级为纯数字展示，不影响统计功能。

**Q: 可以占用 80/443 吗？**  
A: 默认 3333 即为不占用；如确需 80/443，改 `server.js` 顶部 `PORT` 即可，但会与已有 Web 服务冲突，请自行规划。

---

## License

MIT
