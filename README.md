# 重建 Luke 的用户环境

本仓库在 Ubuntu x86_64 的 `/home/luke` 下重建工具和用户服务。账号、私人配置、历史记录和系统服务由用户另行管理。

## 首次安装

1. 准备 Bash、Git、curl、CA 证书、xz、iproute2 和可用的 systemd 用户会话。请管理员为单用户 Nix 准备一个归 luke 所有的空目录 `/nix`。不要更改已有 Nix 安装的所有权。需要退出登录后继续运行服务时，请管理员执行 `loginctl enable-linger luke`。
2. 把仓库放到 `~/.config/home-manager`。首次下载需要能访问 Nix 和 GitHub，此时个人代理还没有启动。
3. 以 luke 身份运行 `bash ~/.config/home-manager/bootstrap.sh`。脚本校验并安装单用户 Nix 2.36.1（已安装时跳过），按锁文件构建并激活 Home Manager。冲突的普通文件会备份为 `*.before-home-manager`。新增的 Nix 源文件需先 `git add`。

## 共用配置

`home.nix` 安装 Git、GitHub CLI、SQLite、Ruff 和 ShellCheck，并管理 Atuin、direnv 和 Vim 配置。`shell.sh` 生成 `.profile` 和 `.bashrc`。SSH 命令也会加载 Nix 环境和本机代理，只有交互式 Bash 才加载历史搜索和目录切换钩子。

各主机共用 Atuin 设置和 Shell、systemd 用户服务的缓存与状态路径。Git 通过 `gh` 访问 GitHub 和 Gist。Home Manager 管理的 `~/.config/git/config` 只读，最后加载可选的 `~/.config/git/local.conf`。请在首次切换前把个人身份、地址重写和其他凭据助手单独保存在这个本机文件中，权限设为 0600。用 `git config --file ~/.config/git/local.conf` 修改个人设置，不要把这个文件加入仓库。

## 日常更新

运行 `bash ~/.config/home-manager/switch.sh`。脚本把短主机名转成小写，自动选择 `luke@h100`、`luke@a800` 或 `luke@3090`，遇到其他主机名会退出。

构建成功后，脚本把激活任务交给独立的 systemd 用户服务。即使 Runner 或 SSH 连接中断，激活仍可继续。激活结束后，脚本会检查之前正在运行的 Amp Runner 和 REX，并尝试恢复已停止的服务。原本未运行的远程服务不会由脚本启动。

如果连接中断，重新登录后先查看日志，确认最近一次激活的退出状态及服务检查结果，再决定是否重试：

```sh
journalctl --user -u home-manager-activate.service -e
```

Shell 只在个人 sing-box 监听 `127.0.0.1:2081` 时设置代理，不依赖系统级服务。

`tools.nix` 固定 mise 的发布版本和校验值，并生成 `~/.config/mise/config.toml`。激活时 mise 下载缺少的 Python、uv、Node.js 和 pnpm 版本，因此首次激活需要联网。项目内的 `mise.toml` 优先于全局配置。更新版本时同步检查项目锁文件，清理旧版本前用 `mise prune --dry-run` 核对虚拟环境依赖。

Shell 和 Agent 服务共用 `home.nix` 中的 PATH，依次查找 Nix Profile、mise shims、`~/.local/bin` 和系统目录。已有服务仍可直接调用 `~/.local/bin/mise` 和 `~/.local/bin/uv`。Shell 保留已激活的 Python 虚拟环境优先级。

## 配置个人代理

如需个人代理，请在本机准备 `~/.config/sing-box/config.json` 和 `~/.config/sing-box/subscription`（单行 HTTPS 地址）。目录权限设为 0700，文件设为 0600。不要把它们放进仓库或 Nix store。首次更新需要一份可用的配置，唯一的入口为 mixed `127.0.0.1:2081`，默认路由指向订阅中的选择器。不要启用 TUN 或控制端口。回环地址不限制本机其他账号访问。

缺少配置时 systemd 跳过代理，缺少订阅时跳过更新。准备好文件后执行：

```sh
systemctl --user restart sing-box.service
systemctl --user start sing-box-update.timer
systemctl --user start sing-box-update.service
systemctl --user list-timers sing-box-update.timer
curl --proxy http://127.0.0.1:2081 --noproxy '' -o /dev/null -w '%{http_code}\n' https://www.gstatic.com/generate_204
```

预期返回 204。新 Bash 会话在个人代理监听后自动使用它。更新任务每天在本地时间 0、6、12、18 点后随机延迟最多五分钟执行。它同步订阅中的节点、内嵌证书、代理组和路由规则，保留本机入口、DNS、规则集、默认路由和管理接口设置。已有节点沿用本机标签，选择器保留仍然可用的默认选项。

配置无变化时，更新任务不会写入文件或重载服务。变更前后都检查连通性，变更后检查失败会恢复原配置。最近五份成功更新前的配置保存在 `~/.local/state/sing-box/`。Home Manager 回滚不会恢复私人配置。

## 恢复 Agent

`bootstrap.sh` 从官方发行包安装缺失的 Amp、REX 和 Pi（1.10.0），校验 SHA-256 并保留已有安装。日常运行 `switch.sh` 不下载 Agent。

三台主机都由 Home Manager 管理 Amp Runner 和 REX 服务。Runner ID 取小写短主机名。`agents/host.sh` 为 a800 启用远程终端，为 h100 启用门户，3090 使用默认访问设置。

如果已有手工安装的服务文件，请在独立 SSH 会话中执行 `HOME_MANAGER_BACKUP_EXT=before-agents bash ~/.config/home-manager/switch.sh`，备份冲突的普通文件。重启 Runner 会中断当前连接。

首次安装不会自动启用远程访问。登录 Amp 后，按以下步骤启用 Runner。自启动链接指向 Home Manager 管理的服务文件，避免固定到某一代 Nix Store 路径。

```sh
units=$HOME/.config/systemd/user
ln -sfn ../amp-runner.service "$units/default.target.wants/amp-runner.service"
systemctl --user daemon-reload
systemctl --user restart amp-runner.service
systemctl --user is-active amp-runner.service
```

如需启用 REX，请先核对 Tailscale 网络和 `agents.nix` 中的访问范围，再将上述命令中的 `amp-runner.service` 换成 `rex.service`。
