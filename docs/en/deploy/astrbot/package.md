# Script Deployment

AstrBot provides installation scripts for Linux, macOS, WSL, and Windows. The scripts install `uv`, AstrBot, and Python 3.12.

## Linux / macOS / WSL

Interactive installation:

```bash
curl -fsSL https://docs.astrbot.app/install.sh | bash
```

Unattended installation:

```bash
curl -fsSL https://docs.astrbot.app/install.sh -o install.sh
bash install.sh --language en-US --download-source official --non-interactive
```

`--download-source` accepts `china`, `official`, or `custom`. The default language is English. If the source is omitted, Chinese uses the mainland China mirrors; English and Japanese use official sources.

### 32-bit x86 Linux (i686)

There is no official CPython 3.12 build for i686, and several native dependencies no longer ship i686 wheels. The installer detects `i386`–`i686` automatically and switches to the native flow: build CPython 3.12 from source, create a virtual environment, apply the pins in `requirements-i686.txt`, and skip optional features with no i686 build (vector search, xls/xlsx parsing, FishAudio TTS, SILK voice, PDF skill, image processing). `cryptography` also has no i686 wheel, but `dashscope` and `mcp` require it, so the script installs the Rust toolchain and compiles it from source; when the system OpenSSL is older than 1.1.1e (Ubuntu 18.04 ships 1.1.1), it also builds a static OpenSSL 3.0 to link against.

To install from a local checkout, run `bash scripts/install-i686.sh` (requires `gcc`, `make`, OpenSSL headers, and a downloader; the script attempts to install them via apt and installs Rust automatically). Pass `--with-pillow` to compile Pillow from source for image processing; otherwise the image helpers degrade gracefully when Pillow is absent.

## Windows

Run these commands in PowerShell 5.1 or PowerShell 7+.

Interactive installation:

```powershell
irm https://docs.astrbot.app/install.ps1 | iex
```

Unattended installation:

```powershell
Invoke-WebRequest https://docs.astrbot.app/install.ps1 -OutFile install.ps1 -UseBasicParsing
.\install.ps1 -Language en-US -DownloadSource official -NonInteractive
```

`-DownloadSource` accepts `china`, `official`, or `custom`. The default language is English. If the source is omitted, Chinese uses the mainland China mirrors; English and Japanese use official sources.

The mainland China option also configures the USTC mirror for Python 3.12 and retries with the official Python source on failure. Existing Python mirror environment variables or explicit options take priority.

## After Installation

The installer runs `uv tool update-shell`. Reload the environment for your shell:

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

Then run these commands manually:

```bash
astrbot init
astrbot run
```

> AstrBot installed by the script is managed by uv. See [Update AstrBot](../update.md#package) for the upgrade steps.
