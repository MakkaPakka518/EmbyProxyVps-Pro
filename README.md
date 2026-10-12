# Emby 反代管理面板（VPS 版 · 伪装版）

> 由 Cloudflare Workers 版反代面板移植的 VPS 自托管版本。零依赖 Node 实现，**不占用 80/443 端口**，支持**前后端分离**（前端登录域名与后端推流域名不同），只反代前端域名也能自动识别并反代后端推流。
>
> **本仓库为公开部署版：`server.js` 已做代码混淆 + 压缩，可正常部署使用，但源码不可阅读、不可修改。** 需要源码/二开请走私有渠道。

- **管理面板**：iOS 风格 UI（Apple 设计语言），系统级 SF 字体，SF Symbols 风格 SVG 图标（无 emoji），支持深色模式
- **节点列表自动展示延迟**：每个节点卡片自动测速并实时显示延迟，点击徽章可重新测速
- **节点图标**：内置 TFEL Emby 图标库（528 个透明 PNG），添加/编辑节点时可搜索选择
- **源站保护**：节点源站地址默认隐藏（点击才可查看），**订阅用户不可见源站地址**，也无测速权限
- **伪装设备请求头**：每个节点可开启伪装，把该节点的客户端/版本/设备名/UA 整体替换成指定 Emby 客户端（预设模板或手动填写），请求头、URL 参数、请求体、PlaybackInfo 响应身份字段全部改写；还支持**模拟 IP**（抹除真实客户端/VPS 链路 IP，只传自定义伪装 IP）
- **播放统计图**：Chart.js 图表 —— 过去 7 天播放趋势折线 + 今日各节点播放柱状图
- **部署**：四文件 `server.js`（薄入口）+ `server.jsc`（V8 字节码）+ `core.node`（原生核心）+ `panel.html`，安装脚本自动装固定 Node v22.23.2 + bytenode，systemd 常驻

---

## 特性一览

| 能力 | 说明 |
| --- | --- |
| 端口 | 默认 `3333`，不占用 80/443 |
| 认证 | 三档：管理员密钥 `ADMIN_TOKEN` > 网页密码（可选）> 订阅者密钥 |
| 节点反代 | 前缀路由表：`/xxx/**` → 目标地址，多目标逗号分隔自动 failover |
| 前后端分离 | 只需填/反代**前端域名**，媒体源站自动识别并回源推流 |
| URL 双形式改写 | 已知源站 → 同源简洁形式；未知媒体源站 → 携带完整源站 URL 的绝对回源形式 |
| `/emby` 前缀回退 | 目标对不上时自动尝试 `目标地址/emby/...` |
| 伪造请求头 | 每节点可选 `strict` / `dual` / `realip_only` / `off` 模式（Origin / Referer / X-Real-IP） |
| 伪装设备请求头 | 每节点可选：预设模板（SenPlayer / EplayerX / Forward / Hills / Yamby）或手动填写 Client / Version / Device / UA，请求头 + URL 参数 + 请求体 + 响应身份字段整体改写；另支持模拟 IP（抹除真实链路 IP 只传伪装 IP） |
| WebSocket | 升级请求透明透传 |
| 静态资源缓存 | 图片等静态资源缓存提速；带鉴权态的请求不缓存，防止串号 |
| 自动测速 | 节点列表加载后自动 ping 全部节点并展示延迟，点击徽章重新测速，支持一键全部测速（仅管理员） |
| Rex 一键导入 | 节点卡片「Rex导入」按钮生成 `rex://import?type=emby&scheme=...&host=域名/前缀&port=...&username=...&password=...` 链接（凭据默认取节点保活账号，可改），复制后在 Rex 播放器里粘贴即导入该反代节点，特殊字符自动 URL 编码 |
| 自动保活（节点级） | 每个反代节点独立开关 + 独立间隔（默认 3 天，支持小数）+ 独立凭据，按各自间隔自动模拟一次真实播放：拉取播放链接 → 随机 60~300MB 模拟拉流 → 完整播放会话（比例化起点 + 随机 60~90s 时长 + 15~20s 心跳）→ 结束并清除播放记录，防止上游 Emby 账号/线路被回收；**失败每 6 小时自动重试直到成功**；未配置凭据的节点须真实可达才判成功；节点卡片带「保活」按钮可手动触发完整保活并即时查看结果；模拟请求附带节点伪装 UA（未配置则用内置 SenPlayer 全套 UA） |
| IPv6/IPv4 优先 | 全局可选"自动 / IPv6 优先 / IPv4 优先"（系统级 DNS 顺序），单个节点可单独覆盖（http 目标）；缺对应地址族自动回退 |
| 双栈监听 | 服务同时监听 IPv4 + IPv6，纯 IPv4 / 纯 IPv6 / 双栈机器均可访问面板 |
| 节点图标 | 内置 TFEL 图标库（528 个），添加节点时搜索选择，卡片显示对应图标 |
| 源站保护 | 管理员：源站链接默认隐藏，点击"点击查看"展开；订阅者：源站完全不可见，且无测速权限 |
| 拖拽排序 | 节点卡片可拖拽排序，自动保存 |
| 播放统计 | 仅按 `/PlaybackInfo` 播放点火计数，按节点/天聚合；Chart.js 展示 7 天趋势折线图 + 今日各节点柱状图 |
| 管理功能 | 节点增删改、多线路动态添加、订阅者管理、导入导出备份、缓存清理 |

---

## 目录结构

```
emby-proxy/
├── server.js          # 薄入口（加载字节码，无业务逻辑）
├── server.jsc         # 全部业务逻辑（V8 字节码，不可读不可改）
├── core.node          # 原生二进制核心（C++ 编译，核心算法不可读）

├── panel.html         # 管理面板前端（iOS 风格）
├── data/
│   ├── config.json    # 管理员密钥 / 网页密码 / 订阅者 / 前后端域名 / 网络优先
│   ├── routes.json    # 反代节点路由表
│   └── stats.json     # 播放统计
└── test-upstream.js   # （可选）本地模拟 Emby 源站，用于自测
```

---

## 部署

### 方式一：一键脚本（推荐）

把 `install.sh`、`server.js`、`server.jsc`、`core.node`、`panel.html` 五个文件放同一目录，然后：

```bash
sudo bash install.sh
```

（GitHub 仓库上传后，也可以一行搞定，无需下载文件：）

```bash
curl -sSL https://raw.githubusercontent.com/MakkaPakka518/EmbyProxyVps-Pro/refs/heads/main/install.sh | bash
```

脚本自动完成全部步骤：**下载并安装固定版本 Node.js v22.23.2**（字节码绑定该版本，脚本自动装，无需手动安装）→ 安装 bytenode 依赖 → 下载程序文件 → 生成管理密钥 → 初始化配置 → 注册 systemd（开机自启 + 崩溃自动重启）→ 验证面板 → 输出面板地址和管理密码。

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

Node.js v22.23.2（安装脚本自动下载，字节码绑定该版本）；需 `npm install bytenode`（安装脚本自动完成）。

### 第一步：建目录、放文件

```bash
mkdir -p /opt/emby-proxy/data
```

把 `server.js`、`panel.html` 上传到 `/opt/emby-proxy/`（宝塔文件上传 / scp 均可），再 `ls -l /opt/emby-proxy/` 确认两个文件都在。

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

保存后节点卡片会**自动开始测速**，展示最佳线路延迟（如 `32ms`），点击延迟徽章可重新测速。节点卡片默认不显示源站地址，点击「点击查看」才展开；**订阅者登录后看不到源站地址**（显示"仅管理员可见"），也无法发起测速。

### 前后端分离设置（关键）

- **前端域名**：Emby 前端登录域名（例如 `emby.example.com`）
- **后端域名**：后端推流域名（例如 `stream.example.com`，可留空）

只需把**前端域名**加到反代节点。当播放请求返回的媒体地址指向后端域名（或任何未配置的未知源站）时，面板**自动识别**（`/videos/`、`/stream/`、`/audio/`、`.m3u8`、`.ts`、`.mp4`、`.mkv`、`.flv` 等特征）并按"完整源站 URL"形式回源，客户端无需感知后端域名。

### IPv6 / IPv4 优先设置

- **全局（反代配置卡）**：`自动`（跟随系统默认）/ `全局优先 IPv6` / `全局优先 IPv4`，保存后立即生效，影响所有节点的转发与测速。
- **单节点（添加/编辑节点）**：`跟随全局` / `本节点优先 IPv6` / `本节点优先 IPv4`，可单独覆盖全局设置，适合个别线路只有 IPv4（或 IPv6）的场景。
- 节点优先级只对 `http://` 目标生效（`https://` 涉及证书校验不能换连接 IP）；指定地址族连不上时**自动回退**到另一族，不会导致节点不可用。
- 面板服务本身双栈监听（IPv4 + IPv6），纯 IPv4、纯 IPv6、双栈机器都能打开面板；一键脚本自动检测公网地址并输出可直接访问的链接（IPv6 地址自动带 `[]`）。

### 伪装设备请求头（本版独有）

添加/编辑节点时，打开「伪装设备请求头」开关，可把该节点发出的请求伪装成指定 Emby 客户端设备（适合源站对客户端设备做识别/风控的场景）：

| 字段 | 说明 |
| --- | --- |
| 快速模板 | 一键填充预设：SenPlayer（iPhone）/ EplayerX（iPhone 17 Pro Max）/ Forward（iPhone）/ Hills（PD2505）/ Yamby（vivo-V2505A），选完可再手动微调 |
| Client | 客户端名（`x-emby-client`、授权头 `Client=`、请求体 `Client` 字段） |
| Version | 版本号（`x-emby-client-version`、授权头 `Version=`、请求体 `Version` 字段） |
| Device | 设备名（`x-emby-device-name`、授权头 `Device=`、请求体 `Device/DeviceName` 字段） |
| User-Agent | 完整伪装 UA（`User-Agent` 头） |
| 模拟 IP（可选） | 自定义伪装 IP（如 `1.2.3.4`），填了即抹除真实链路 IP，只传此 IP |

开启后自动改写 4 处：
1. **请求头**：`User-Agent`、`X-Emby-Authorization` / `Authorization` 里的 `Client=` / `Version=` / `Device=`、`x-emby-client` / `x-emby-client-version` / `x-emby-device-name`
2. **URL 参数**：`x-emby-client`、`X-Emby-Device-Name` 等同名 query
3. **请求体**：POST 的 JSON 里的 `Client` / `ClientName` / `Version` / `Device` / `DeviceName`（仅小于 100KB 的 JSON 请求）
4. **响应体**：`PlaybackInfo` 返回 JSON 里的同名身份字段（客户端侧看到的也一致）

**模拟 IP**（填了才生效）：转发前先**删除** `X-Forwarded-For`（含真实客户端链与 VPS 地址链）、`X-Real-IP`、`X-Client-IP`、`CF-Connecting-IP`、`True-Client-IP`、`Forwarded`、`Via`、`X-Originating-IP`、`X-Forwarded-Server`、`Client-IP` 等所有 IP 相关头，再统一设置为 `X-Forwarded-For: <伪装IP>`、`X-Real-IP: <伪装IP>`、`X-Client-IP: <伪装IP>`——源站只能看到伪装 IP，看不到你的真实 IP 和 VPS IP。即使节点开了「严格/兼容（IP 透传）」也会被伪装 IP 覆盖（模拟 IP 优先）。

留空的字段不改写（例如只填 Device + UA，其余原样透传）。伪装与「模式」（IP 透传）互不干扰，可同时开启。

### 自动保活（本版新增）

> 目的：有些上游 Emby 账号/线路长期无人观看会被回收或冻结。保活会在后台按设定间隔模拟一次「真实播放」：拉取播放链接 → 拉流 → 上报播放进度 → 结束会话，让上游认为有人在正常观看。

**配置位置**：保活已经融入**每个反代节点**——编辑节点时在「自动保活」区域配置（节点编辑弹窗里），不再有全局保活卡片。每个节点独立开关、独立间隔、独立凭据，互不影响。

| 配置项 | 说明 |
| --- | --- |
| 自动保活（开关） | 节点级开关，打开后该节点按自己的间隔自动执行保活 |
| 保活间隔（天，可填小数） | 该节点自己的间隔，默认 3 天（如 14 天、0.5 = 12 小时） |
| 上游 API Key | 该节点保活用的 API Key（可选，优先于账号密码） |
| 保活账号 + 密码 | 该节点保活专用账号密码（不同节点可填不同账号） |

**节点卡片上的手动按钮**：每个节点卡片右侧有「保活」按钮——对该节点立即执行一次**完整保活**（连通性探测 → 账号登录 → 获取媒体条目 → 拉取播放链接 → 随机 60~300MB 模拟拉流 → 播放会话开始 → 比例化起点心跳进度 → 停止会话 → 清除播放记录），点完弹窗逐步骤展示 ✓/✗，结果会写进该节点的「上次」状态。

**节点卡片上的状态行**：每个节点卡片会显示保活状态——「已开启 · 14天」表示该节点开启了保活且间隔 14 天；旁边还会显示最近一次保活结果（成功/失败）。没开保活的节点显示「关闭」。

**凭据优先级（每个节点各自独立）**：节点 API Key → 节点保活账号/密码。全部为空则只做「探测保活」（连通性探测 + 服务探测，**必须真实可达才算成功**，避免目标离线仍误报成功、误进倒计时）。订阅用户看不到节点账号密码和 API Key（接口已脱敏）。

**模拟拉流（随机 60~300MB）**：为了让模拟更像真实播放，拉流目标随机 60~300MB（Range 请求 + 流式读取到量即停，不会拉整个视频卡死），按片源实际码率约等于几十秒到几分钟的播放量；间隔数天才一次，对带宽和上游几乎无影响。拉流**先校验可播（200/206）再上报进度**，拉流失败直接中止会话上报，不会产生假播放记录。

**模拟播放会附带节点 UA**：保活请求统一使用该节点「伪装设备请求头」里配置的 UA / 客户端 / 设备名（没开伪装就用内置 SenPlayer 全套：`SenPlayer/6.2.2` + iPhone）。请求格式完全按原生客户端来（X-Emby-Authorization 认证头，**不是 Web 格式**），很多 Emby 会拒绝 Web 客户端模拟。

**保活不污染观看历史**：播放起点按片源总时长比例化随机（5%~10% 处开始，总时长未知回退 1~89 秒），时长随机 60~90 秒，心跳间隔随机 15~20 秒；播完自动清除播放记录（UserData 重置 Played/PlayCount/继续观看进度），不标记已观看，不会在客户端里留下假记录。

### 其他功能

- **订阅者**：添加订阅密钥，订阅者用它登录后只能访问面板中启用的反代（只读），无法管理配置，也**无法查看任何节点源站地址**（后端已打码）。
- **全部测速 / 点击徽章重测**：对任意节点执行 HEAD 探测，显示延迟与状态（仅管理员）。
- **清理缓存**：清除已缓存的静态资源。
- **导出 / 导入备份**：一键备份/恢复全部节点与前后端配置。
- **统计**：按节点查看每日播放点火次数与独立 IP 数；图表区展示**过去 7 天播放趋势折线图**与**今日各节点播放柱状图**（Chart.js，CDN 不可用时自动降级为纯数字）。
- **深色模式**：顶栏太阳/月亮按钮切换，自动记忆。
- **账户**：顶栏头像或账户按钮打开账户弹窗，可修改网页登录密码、查看角色、退出登录。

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
- **升级版本**：用新版 `server.js` / `panel.html` 覆盖 `/opt/emby-proxy/` 里的同名文件，然后 `systemctl restart emby-proxy`（配置和数据都在 `data/`，不会被覆盖）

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

## 原理讲解（小白必读，部署遇到疑问再看）

### 0. 一键脚本为什么要问两个问题？

脚本开始会依次问两件事，直接回车即可：

- **请输入面板端口**：面板服务监听在哪个端口。直接回车用默认 `3333`；想换就输入一个数字（如 `8080`），回车确认。选择端口时避开已在用的端口即可。
- **请输入面板管理密码**：这就是以后登录面板时输入的密码（管理密钥）。直接回车自动生成一串随机密码（脚本结束会打印给你）；想自己定就输入，回车确认。

两个问题都只问一次（首次安装）。**已经装过的机器再跑脚本**，端口仍会让你确认，但密码不会再问（保留你之前的密码，节点/订阅者配置也不动，相当于升级）。

如果是在纯自动化的环境跑（没有终端、无人值守），脚本检测不到交互输入会自动跳过提问，端口用默认 `3333`、密码自动随机生成，行为与旧版一致。

### 1. systemd 是什么？为什么用它？

直接跑 `node server.js` 有两个问题：**一关 SSH 窗口程序就死了**，**服务器重启也不会自启**。systemd 是 Linux 自带的进程管家，用它托管程序后：开机自动启动、程序崩了自动拉起、24 小时在后台跑。托管文件叫"服务文件"，存在 `/etc/systemd/system/` 下。

### 2. service 文件每行是什么意思？

```text
[Unit]
Description=Emby Proxy Manager (VPS)   # 服务显示名，只用于展示
After=network.target                   # 等网络就绪后再启动

[Service]
WorkingDirectory=/opt/emby-proxy       # 工作目录：程序找 server.js 和 data/ 就靠它
ExecStart=/usr/bin/node server.js      # 启动命令 = node + 空格 + 脚本名
Restart=always                         # 进程退出就自动重启
RestartSec=3                           # 崩了等 3 秒再拉起

[Install]
WantedBy=multi-user.target             # 开机自启（multi-user = 正常登录运行级别）
```

### 3. ExecStart 的 node 路径怎么填？

先在服务器跑 `which node` 拿到 node 的**真实绝对路径**，原样填到 `ExecStart=` 后面（中间有空格）：

```text
ExecStart=/usr/bin/node server.js     ← 正确：真实绝对路径 + 空格 + server.js
ExecStart=$(which node) server.js     ← 错误：systemd 不会执行 $( ) 命令替换，启动直接失败
ExecStart=node server.js              ← 错误：systemd 环境里 PATH 不完整，找不到 node
```

### 4. systemctl 命令都是干嘛的？

| 命令 | 作用 |
| --- | --- |
| `systemctl enable --now emby-proxy` | 开机自启 + 立即启动（一条顶两步） |
| `systemctl restart emby-proxy` | 重启（改配置 / 换文件后用它） |
| `systemctl stop emby-proxy` | 停止 |
| `systemctl status emby-proxy` | 看状态，`active (running)` = 正常 |
| `systemctl daemon-reload` | 改了 service 文件后让 systemd 重新读一遍 |
| `journalctl -u emby-proxy -f` | 实时滚动日志（Ctrl+C 退出） |

### 5. 为什么改完配置必须 restart？

面板启动时把配置读进内存，直接改文件不会自动生效。`systemctl restart` 会先杀掉旧进程、再按新文件拉起，是唯一可靠的重载方式。如果此时再手滑跑一个 `node server.js`，会出现两个进程抢 3333 端口，表现为 `listen EADDRINUSE`。

### 6. IPv6/IPv4 优先是怎么实现的？

- **全局优先**：面板通过 Node 的 `dns.setDefaultResultOrder()` 改变系统 DNS 解析顺序——`ipv6first` 让解析结果里 IPv6 地址排前面、`ipv4first` 让 IPv4 排前面。它影响的是所有转发与测速请求的"连接目标地址族偏好"，目标本身没有对应地址族时系统会自动落到另一族，所以不会把节点搞挂。该能力需要 Node ≥ 17（`ipv4first` 需 Node ≥ 18），低版本面板自动忽略此设置，按系统默认行为走。
- **节点级优先**：单个节点选了"优先 IPv6 / 优先 IPv4"时，面板在转发前先把目标域名按指定地址族解析出来（`dns.resolve6` / `dns.resolve4`），用解析出的 IP 直连，同时把 `Host` 头保留为原始域名，保证源站按域名认人。仅对 `http://` 目标生效，因为 `https://` 要做证书校验（SNI 必须匹配域名），不能偷偷换成 IP。指定地址族连不通时自动回退原域名连接。
- **一键脚本的输出地址**：脚本优先用 `curl -4` 探测公网 IPv4（多个备用服务商），探测不到再用 `curl -6` 探测 IPv6。拿到 IPv6 时自动加上方括号（`http://[2001:db8::1]:3333/`），浏览器才能正确识别；全是内网的环境则退回网卡地址兜底。
- **双栈监听**：`server.listen(PORT)` 不指定地址时，Node 监听系统全部地址（IPv6 双栈、IPv4 自动映射），所以纯 IPv4、纯 IPv6、双栈 VPS 都能打开面板，不会再出现"绑定 0.0.0.0 导致 IPv6 机器打不开"的问题。

### 7. 伪装设备请求头是怎么实现的？

Emby 客户端每次请求都会带上自己的"设备身份"：`User-Agent`（浏览器/客户端 UA）、`X-Emby-Authorization`（含 `Client="xxx", Device="xxx", Version="xxx"`）、`x-emby-client` / `x-emby-client-version` / `x-emby-device-name` 头，以及 URL 里的同名参数；POST 的 JSON 请求体里也常常带 `Client` / `Device` / `Version` 字段。源站可以根据这些判断"请求来自哪个客户端、哪台设备"，进而做设备级限流、识别或风控。

面板开启伪装后，在**转发请求给源站之前**做四层改写：

1. **请求头替换**：直接覆盖 `User-Agent`；对 `X-Emby-Authorization` / `Authorization` 用正则把 `Client=` / `Version=` / `Device=` 后面的值换成伪装的；再遍历所有头，把 `x-emby-client` / `x-emby-client-version` / `x-emby-device-name` 一并替换。
2. **URL 参数替换**：请求地址 query 里若带 `x-emby-client`、`X-Emby-Device-Name` 等同名参数，一并替换。
3. **请求体替换**：POST 的 JSON 请求体（小于 100KB）用正则把 `"Client"` / `"ClientName"` / `"Version"` / `"Device"` / `"DeviceName"` 字段的值整体替换，替换后同步修正 `Content-Length`（防止 body 长度对不上）。
4. **响应体替换**：`PlaybackInfo` 这类返回 JSON 里同样含设备身份字段，面板在回写客户端前也做同样的替换，保证"请求出去的"和"响应回来的"身份一致，不会穿帮。
5. **模拟 IP（抹除真实链路）**：`X-Forwarded-For` 这类头是**累加链路**——浏览器 → 你的网络 → VPS → 源站，每经过一跳就可能往后追加一个 IP，源站能从中看到你的真实 IP 和 VPS IP。开启模拟 IP 后，面板在转发前先把 `X-Forwarded-For` / `X-Real-IP` / `X-Client-IP` / `CF-Connecting-IP` / `True-Client-IP` / `Forwarded` / `Via` / `X-Originating-IP` / `X-Forwarded-Server` / `Client-IP` 这些头**全部删掉**（抹掉整条链路痕迹），再只设置 `X-Forwarded-For` / `X-Real-IP` / `X-Client-IP` 为你填的伪装 IP。这样源站按 IP 统计时只会看到伪装 IP。

哪个字段留空就跳过哪个（不覆盖）；预设模板只是帮你把常用的四件套填好，本质是节省输入时间。注意：设备伪装和 IP 伪装都是**应用层伪装**，改变的是 HTTP 头与 JSON 里的标识；**模拟 IP 只影响源站按 HTTP 头做的 IP 统计/风控**，改变不了 TCP 层的真实出口 IP——源站若按连接 IP 做更严格的风控，仍需配合「模式」里的 IP 透传等方案（此时透传的真实 IP 也会被模拟 IP 覆盖，二者取模拟 IP 优先）。

---

### 8. 自动保活是怎么实现的？

保活本质是把一个 Emby 原生客户端的「完整播放动作」在后台跑一遍，让上游以为有人在看。完整流程：

1. **鉴权**：优先用配置的 API Key（`api_key` 参数）；没有则用账号密码走 `POST /emby/Users/AuthenticateByName` 登录换令牌。登录响应直接带 `User.Id`，不用再请求用户列表（共享站用户列表接口可能 403/500）。
2. **找一部片**：`GET /emby/Items?Recursive=true&Limit=1&SortBy=DateCreated` 拿最近入库的一条媒体（不按"最近观看"取，避免依赖用户级接口权限）。
3. **拉播放链接**：`POST /emby/Items/{id}/PlaybackInfo`，拿到 `MediaSourceId` 和 `PlaySessionId`。
4. **模拟拉流**：`GET /emby/Videos/{id}/stream?MediaSourceId=...&Static=false`，带 `Range` 请求随机拉取 **60~300MB** 流量（流式读取到量即停，按片源码率接近真实播放数据量又不会卡死）；**先校验可播（200/206）再上报进度**，拉流失败直接中止会话上报。
   - 很多账号没有**转码/Remux 权限**，`Static=false` 会返回 400 → 自动降级 `Static=true` 再拉一次（同样随机 60~300MB，**必须带 Range**，否则会拉整个视频文件把请求挂死）。
5. **上报播放会话**：按原生客户端格式依次 POST：
   - `Sessions/Playing`（开始）：带 `PlaySessionId`（无则生成 `bemby-时间戳`）、`MediaSourceId`、`PositionTicks`=起点、`CanSeek=true`、`IsPaused=false`，字段齐全
   - `Sessions/Playing/Progress`（心跳）：**起点按片源总时长比例化随机 5%~10%**（总时长未知回退 1~89 秒），播放时长随机 60~90 秒，**心跳间隔每拍随机 15~20 秒**
   - `Sessions/Playing/Stopped`（结束）：结束后约 1.5 秒自动重置 UserData（`Played:false` / `PlayCount:0` / 继续观看进度清 0），**不标记已观看、不残留假播放记录**
   三个接口都带 `api_key` + 原生 `X-Emby-Authorization` 认证头。

**为什么必须用原生格式**：Emby 服务端会校验 `X-Emby-Authorization` 里的 Client/Device/Version。用 Web 格式（Client="Emby Web"）模拟会被很多站直接拒绝。

**节点级配置怎么用**：保活配置存在**每个节点自己身上**（`kaEnabled` / `kaDays` / `kaToken` + 节点账号 `nodeUser`/`nodePass`），随节点一起保存在 routes.json；普通用户接口里 `kaToken` / `nodeUser` / `nodePass` 都会脱敏为 `***`，防止泄露。从旧版（全局保活卡片）升级时，旧配置会自动迁移到对应节点，不会丢。

**间隔怎么生效**：启动时扫描所有开启保活的节点 + 每小时检查一次；每个节点按**自己的间隔**判断是否到期——**上次成功**按设定天数间隔；**上次失败则每 6 小时自动重试一次直到成功**（避免故障节点长期失联）。到期节点顺序执行（避免并发打爆上游），执行加锁防重入，结果写回该节点的最近记录（面板节点卡片可见上次结果）。手动点「保活」按钮时不受调度锁影响单节点执行，但如果调度正在跑会提示稍候。

**UA 跟随节点**：保活请求头统一用该节点配置的伪装 UA 全套（Client/Device/Version/UA）；节点没开伪装时用内置 SenPlayer 模板，保证模拟请求与节点真实播放特征一致。

## License

MIT
