# DeepSeek-Gateway Docker Compose 部署文档（192.168.100.16）

> 项目：github.com/TesterNaN/deepseek-gateway（DeepSeek API 分发网关：虚拟 Key / 余额计费 / 并发限制 / 自定义定价）
> 目标主机：**192.168.100.16**，部署目录 **/opt/deepseek-gateway**
> 资源约束：磁盘剩 53G（镜像+数据约 1G，无压力）、内存剩 2.5G（服务已限 512m，实际占用 ~150M，无压力）

---

## 0. 部署结构预览

```
/opt/deepseek-gateway/
├── docker-compose.yml      # 容器编排（已生成）
├── Dockerfile              # 镜像构建（已生成）
├── .dockerignore           # 构建排除（已生成）
├── requirements.txt        # 依赖（已补齐隐式依赖）
├── app/  run.py            # 应用代码
└── data/                   # ← 数据目录（需手动创建）
    ├── keys.db             # SQLite：虚拟Key/余额/管理员密码哈希（从本机传入）
    └── config.json         # 端口配置（从本机传入）
```

容器端口：**5000**=代理业务入口（客户端调用），**8000**=管理面板（浏览器操作）。

---

## 1. 【Windows 本机】打包并上传

> 注意：**不要**用 `scp -r` 直接拷整个项目（.venv 虚拟环境几百 MB 会一起传）。
> 用 tar 打包排除 .venv / .git，只传源码 + 数据文件。

在 Windows 的 PowerShell / CMD 里执行（项目目录下）：

```powershell
cd D:\workbuddy\开发\deepseek-gateway

# 1) 打源码包（排除虚拟环境、git、数据文件）
tar -cf dsgw.tar --exclude=.venv --exclude=.git --exclude=__pycache__ --exclude=keys.db --exclude=config.json .

# 2) 上传：源码包 + 数据文件（keys.db 含管理员固定密码，config.json 为默认端口配置）
scp dsgw.tar keys.db config.json root@192.168.100.16:/opt/
```

> 如果没装 scp，可用 WinSCP / Xshell 内置传输，把上面 3 个文件传到 `/opt/` 即可。
> 如果 16 的 ssh 端口不是 22，加 `-P 端口号`（scp 是小写 p 也是 -P 大写在 scp 里用 -P）。

---

## 2. 【192.168.100.16】解压准备

```bash
# 创建项目目录和数据目录
mkdir -p /opt/deepseek-gateway/data
cd /opt/deepseek-gateway

# 解压源码包
tar -xf /opt/dsgw.tar

# 把数据文件放进 data/ 目录（容器通过 bind mount 读取，路径不能错）
mv /opt/keys.db /opt/config.json /opt/deepseek-gateway/data/

# ⚠️ 关键：Docker 端口映射下 admin_host 必须改 0.0.0.0
# 默认 config.json 里 admin_host=127.0.0.1，容器内服务只监听回环地址，
# 端口映射进来的流量进不到容器网卡，会导致 8000 管理面板外部无法访问（5000 正常）。
sed -i 's/"admin_host": "127.0.0.1"/"admin_host": "0.0.0.0"/' data/config.json

# 确认结构
ls -l /opt/deepseek-gateway/data/
# 应看到: config.json  keys.db
```

---

## 3. 【192.168.100.16】构建并启动

```bash
cd /opt/deepseek-gateway

# 构建镜像并后台启动（首次会拉 python:3.13-slim 基础镜像，约几十 MB）
docker compose up -d --build

# 查看启动日志（首次启动会打印管理员信息；容器数据卷挂载正确则提示"管理员密码已持久化"）
docker compose logs --tail 50
```

**验证服务正常：**

```bash
# 管理面板：HTTP 307 → 登录页重定向 = 正常
curl -s -o /dev/null -w "admin:%{http_code}\n" http://127.0.0.1:8000/

# 代理入口：HTTP 401 = 正常（未带虚拟Key被拒）
curl -s -o /dev/null -w "proxy:%{http_code}\n" http://127.0.0.1:5000/
```

> 若基础镜像拉取失败（内网限制），配置镜像加速：编辑 `/etc/docker/daemon.json`，加
> `{"registry-mirrors": ["https://docker.m.daocloud.io", "https://dockerproxy.com"]}` 后 `systemctl restart docker`。

---

## 4. 浏览器访问管理面板

- 地址：`http://192.168.100.16:8000`
- 用户名：`admin`
- 密码：**`<你的管理员密码>`**（从本机 keys.db 带入，已持久化，重启不变）

登录后务必立即做：

1. **修改密码** → 改成你自己的
2. **上游配置** → 填 DeepSeek 真实 `sk-` Key → 保存
3. **虚拟密钥管理** → 添加新 Key → 填租户名 + 初始余额（元）→ 生成 `sk-xxx` 子 Key

---

## 5. 客户端调用（分发出去的虚拟 Key）

```bash
curl http://192.168.100.16:5000/chat/completions \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer sk-分发的虚拟key" \
  -d '{"model":"deepseek-chat","messages":[{"role":"user","content":"Hello"}]}'
```

| 路径 | 功能 |
|---|---|
| `/chat/completions` | 对话补全 |
| `/responses` | Responses API |
| `/models` | 模型列表 |
| `/user/balance` | 余额查询 |

额度机制：每次请求按 token×模型单价自动扣余额，**余额不足返回 HTTP 402**；每个虚拟 Key 可单独设最大并发数。

---

## 6. 运维命令（【192.168.100.16】）

```bash
cd /opt/deepseek-gateway

docker compose ps            # 查看状态
docker compose logs -f       # 跟踪日志
docker compose restart       # 重启
docker compose down          # 停止并删除容器（数据保留在 ./data/）
docker compose up -d --build # 修改代码后重建
```

**备份数据**（SQLite 单文件，定期拷走即可）：

```bash
cp /opt/deepseek-gateway/data/keys.db /opt/deepseek-gateway/data/keys.db.bak.$(date +%F)
```

---

## 7. 注意事项

- **管理面板 8000 端口暴露在公网有风险**（拿到密码即可改上游 Key）。测试机可先暴露使用；生产建议只绑内网或加 nginx 反代 + IP 白名单。
- **admin_host 必须是 0.0.0.0**：Docker 部署下 config.json 的 `admin_host` 若为 `127.0.0.1`，管理面板外部访问不通（容器内只监听回环地址，端口映射失效）。部署步骤第 2 步已用 sed 处理；如果将来手动改过 config.json，记得保持 `0.0.0.0`。
- 上游真实 Key 只存服务器 `data/keys.db`，对外只发虚拟 Key，泄露无风险。
- 容器数据都在 `./data/`，`docker compose down` 不会丢数据；只有删掉 `data/keys.db` 才重置。
- 磁盘 53G / 内存 2.5G：镜像 ~400M，数据 <1M，512m 内存上限，完全够。
