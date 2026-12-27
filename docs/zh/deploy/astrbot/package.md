# 脚本部署

AstrBot 提供 Linux、macOS、WSL 和 Windows 安装脚本。脚本会安装 `uv`、AstrBot 及 Python 3.12。

## Linux / macOS / WSL

交互式安装：

```bash
curl -fsSL https://docs.astrbot.app/install.sh | bash
```

无人值守安装：

```bash
curl -fsSL https://docs.astrbot.app/install.sh -o install.sh
bash install.sh --language zh-CN --download-source china --non-interactive
```

`--download-source` 可选 `china`、`official` 或 `custom`。省略语言参数时默认使用 English；未指定下载源时，中文使用中国大陆加速下载镜像源，英文和日文使用官方源。

### 32 位 x86 Linux（i686）

i686 没有官方 CPython 3.12 预编译包，且部分原生依赖已停止提供 i686 wheel。安装脚本会自动识别 `i386`～`i686` 架构并切换到原生安装流程：从源码编译 CPython 3.12、创建虚拟环境、应用 `requirements-i686.txt` 版本约束并跳过无 i686 构建的可选依赖（知识库向量检索、xls/xlsx 表格解析、FishAudio TTS、SILK 语音、PDF 技能、图像处理）。`cryptography` 同样没有 i686 wheel，但 `dashscope` 与 `mcp` 依赖它，因此脚本会安装 Rust 工具链并从源码编译；若系统 OpenSSL 低于 1.1.1e（如 Ubuntu 18.04 的 1.1.1），脚本还会静态编译 OpenSSL 3.0 供其链接。

如需从本地源码检出自带安装，可运行 `bash scripts/install-i686.sh`（需要 `gcc`、`make`、OpenSSL 头文件与下载工具；脚本会尝试用 apt 安装并自动安装 Rust）。添加 `--with-pillow` 可从源码编译 Pillow 以启用图像处理；否则图像处理助手会在缺少 Pillow 时优雅降级。

## Windows

在 PowerShell 5.1 或 PowerShell 7+ 中运行：

交互式安装：

```powershell
irm https://docs.astrbot.app/install.ps1 | iex
```

无人值守安装：

```powershell
Invoke-WebRequest https://docs.astrbot.app/install.ps1 -OutFile install.ps1 -UseBasicParsing
.\install.ps1 -Language zh-CN -DownloadSource china -NonInteractive
```

`-DownloadSource` 可选 `china`、`official` 或 `custom`；省略语言参数时默认使用 English；未指定下载源时，中文使用中国大陆加速下载镜像源，英文和日文使用官方源。

选择中国大陆源时，脚本也会为 Python 3.12 配置 USTC 镜像，失败后使用官方 Python 源重试。已有的 Python 镜像环境变量或显式参数优先。

## 安装完成后

安装脚本会自动执行 `uv tool update-shell`。请根据你使用的终端重新加载环境：

```bash
# Bash
source ~/.bashrc
# Zsh
source ~/.zshrc
# Fish
source ~/.config/fish/config.fish
# PowerShell
. $PROFILE
```

重新加载后，手动运行：

```bash
astrbot init
astrbot run
```

> 通过脚本部署的 AstrBot 由 uv 管理。升级步骤见[更新项目](../update.md#package)。
