# 重建 Luke 的用户环境

目标是 Ubuntu x86_64 上的 `/home/luke`。在另一台机器上恢复时，需要同时带走本仓库（包括 `flake.lock`）和单独加密保存的私人文件。仓库可以重建工具和用户服务，不能恢复账号、历史记录或系统服务。

## 首次安装

1. 准备 Bash、Git、curl、CA 证书、xz、iproute2 和可用的 systemd 用户会话。请管理员为单用户 Nix 准备一个归 luke 所有的空目录 `/nix`。不要更改已有 Nix 安装的所有权。需要退出登录后继续运行服务时，请管理员执行 `loginctl enable-linger luke`。
2. 把仓库放到 `~/.config/home-manager`。首次下载需要能访问 Nix 和 GitHub，此时个人代理还没有启动。
3. 以 luke 身份运行 `bash ~/.config/home-manager/bootstrap.sh`。脚本校验并安装单用户 Nix 2.36.1（已安装时跳过），按锁文件构建并激活 Home Manager。冲突的普通文件会备份为 `*.before-home-manager`。新增的 Nix 源文件需先 `git add`。

## 两台主机的配置

`home.nix` 为两台机器安装 Git、GitHub CLI、age、SQLite、Ruff 和 ShellCheck，并管理 Atuin、direnv 和 Vim 配置。两台机器的 `.profile` 和 `.bashrc` 都由 `shell.sh` 生成。SSH 命令也会加载 Nix 环境和本机代理，只有交互式 Bash 才加载历史搜索和目录切换钩子。

两台机器共用 Atuin 设置和 Shell、systemd 用户服务的缓存与状态路径。Git 通过 `gh` 访问 GitHub 和 Gist。Home Manager 管理的 `~/.config/git/config` 只读，最后加载可选的 `~/.config/git/local.conf`。请在首次切换前把个人身份、地址重写和其他凭据助手单独保存在这个本机文件中，权限设为 0600。用 `git config --file ~/.config/git/local.conf` 修改个人设置，不要把这个文件加入仓库。

安装脚本将 `hostname -s` 的结果转成小写，因此 `A800` 对应 `luke@a800`。遇到其他主机名时，脚本会在安装前退出。重新登录后，请显式指定对应的配置名：

- h100：`home-manager switch --flake ~/.config/home-manager#luke@h100`
- a800：`home-manager switch --flake ~/.config/home-manager#luke@a800`

两个入口构建同一份配置。Shell 优先使用个人 sing-box（2081），其次使用系统 sing-box（2080）。两者都不可用时，Shell 不设置代理。`amp-runner.service` 和 `amp-runner-home.service` 读取相同的 PATH，已有进程下次启动时生效。首次安装脚本只在 a800 执行文末的 Agent 安装步骤。

`tools.nix` 固定 mise 的发布版本和校验值，并生成 `~/.config/mise/config.toml`。激活时 mise 下载缺少的 Python、uv、Node.js 和 pnpm 版本，因此首次激活需要联网。`~/.local/bin` 下的命令供非交互式 Shell 和 systemd 使用。首次切换前，先备份并移开同名的手工符号链接。项目内的 `mise.toml` 优先于全局配置。更新版本时同步检查项目锁文件，清理旧版本前用 `mise prune --dry-run` 核对虚拟环境依赖。

## 恢复个人代理

从私人备份恢复 `~/.config/sing-box/config.json` 和 `~/.config/sing-box/subscription`（单行 HTTPS 地址）。目录权限设为 0700，文件设为 0600。不要把它们放进仓库或 Nix store。配置需要包含本地分流规则、六个节点和唯一的 mixed 入口 `127.0.0.1:2081`。不要启用 TUN 或控制端口。回环地址不限制本机其他账号访问。

缺少配置时 systemd 跳过代理，缺少订阅时跳过更新。恢复文件后执行：

```sh
systemctl --user restart sing-box.service
systemctl --user start sing-box-update.service
systemctl --user list-timers sing-box-update.timer
curl --proxy http://127.0.0.1:2081 --noproxy '' -o /dev/null -w '%{http_code}\n' https://www.gstatic.com/generate_204
```

预期返回 204。新 Bash 会话在个人代理监听后自动使用它。更新任务每天在本地时间 0、6、12、18 点后随机延迟最多五分钟执行。它只更新匹配节点的地址、端口和凭据。变更前后都检查连通性，变更后检查失败会恢复原配置。最近五份成功更新前的配置保存在 `~/.local/state/sing-box/`。Home Manager 回滚不会恢复私人配置。

## 加密备份和恢复

Nix 安装 age 和 SQLite。恢复密钥 `~/.config/age/home.key` 必须单独保存在密码管理器或离线介质中。首次建立备份且没有旧密钥时，运行 `install -d -m700 ~/.config/age` 和 `age-keygen -o ~/.config/age/home.key`。恢复旧备份必须用原密钥。

运行 `bash ~/.config/home-manager/backup.sh`，将输出的 `.tar.age` 文件复制到另一台设备。脚本会在用户运行时目录暂存明文，逐个快照 Atuin 数据库，加密后解密比对。备份包含个人代理、SSH 授权公钥列表、Amp 设置、Pi 设置和模型配置、Atuin 数据库及其密钥。它不包含 SSH 私钥、登录会话、项目或 Agent 对话。仅从可信来源恢复备份。

在新机器上完成首次安装后，先恢复到空目录，检查后再选择需要的文件：

```bash
set -o pipefail
restore=$(mktemp -d "$XDG_RUNTIME_DIR/home-restore.XXXXXXXX")
age -d -i ~/.config/age/home.key /path/to/backup.tar.age | tar -x -C "$restore"
echo "$restore"
```

确认解密成功后，按原相对路径恢复。先核对 SSH 授权列表，不要直接替换现有文件。恢复 Atuin 前关闭使用它的终端，完整替换数据目录，不要混用新旧数据库和 WAL 文件。恢复代理后按上节启动。完成后清理临时目录。

## 恢复 Agent

`bootstrap.sh` 为缺失的 Amp 和 REX 下载指定版本并校验 SHA-256，按 npm 锁文件安装 Pi 0.85.1，并补齐缺失的 systemd 用户服务文件。它不会降级已有程序，也不会自动启动远程访问。日常 `home-manager switch` 不执行此安装步骤。

重新登录 GitHub、Amp 和 Pi。确认旧机器已退出、Amp Runner 名称 `a800` 可用，且系统 Tailscale 已加入预期网络。检查 `agents/rex.service` 的访问范围后，运行 `systemctl --user enable --now amp-runner.service rex.service`。项目用 `uv sync --locked` 恢复 Python 环境。系统级 Tailscale、SSH、旧代理和流量统计服务均不由本仓库管理。
