#!/usr/bin/env bash
# Install AstrBot natively on 32-bit x86 Linux (i686 / i386).
#
# CPython 3.12 has no i686 build from python-build-standalone, and several native
# dependencies dropped i686 wheels, so this script builds the interpreter from
# source and installs the dependency set that works on i686. Optional features
# without i686 builds are skipped; their imports are lazy in AstrBot.

set -euo pipefail

PYTHON_VERSION="${ASTRBOT_PYTHON_VERSION:-3.12.13}"
PREFIX="${ASTRBOT_I686_PREFIX:-$HOME/.local/astrbot-i686}"
SOURCE_DIR="${ASTRBOT_SOURCE_DIR:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
PIP_INDEX_URL="${ASTRBOT_PIP_INDEX_URL:-https://pypi.org/simple}"
PYTHON_MIRROR="${ASTRBOT_PYTHON_MIRROR:-https://mirrors.huaweicloud.com/python}"
SOURCE_URL="${ASTRBOT_SOURCE_URL:-https://codeload.github.com/Black-Moss/AstrBot-Classic/tar.gz/refs/heads/linux/i686}"
WITH_PILLOW=0

for arg in "$@"; do
  case "$arg" in
    --with-pillow) WITH_PILLOW=1 ;;
    --help|-h)
      cat <<'HELP'
Usage: bash scripts/install-i686.sh [--with-pillow]

Env vars:
  ASTRBOT_I686_PREFIX   Install prefix (default: ~/.local/astrbot-i686)
  ASTRBOT_PYTHON_VERSION CPython source version (default: 3.12.13)
  ASTRBOT_PIP_INDEX_URL PyPI simple index (default: https://pypi.org/simple)
  ASTRBOT_PYTHON_MIRROR CPython source mirror (default: mirrors.huaweicloud.com/python)
  ASTRBOT_SOURCE_DIR    AstrBot checkout (default: parent of this script)
  ASTRBOT_SOURCE_URL    Source archive used when no checkout is found
  ASTRBOT_PYTHON_BIN    Prebuilt i686 python3.12 to reuse (skips source build)
  ASTRBOT_OPENSSL_DIR   Prebuilt OpenSSL prefix for cryptography (skips build)
  ASTRBOT_OPENSSL_MIRROR OpenSSL source mirror (default: https://www.openssl.org/source)

--with-pillow also compiles Pillow from source. The script installs the required
headers via apt when available; without Pillow the image helpers degrade gracefully.
HELP
      exit 0
      ;;
    *) printf 'Unknown option: %s\n' "$arg" >&2; exit 2 ;;
  esac
done

info() { printf '[INFO] %s\n' "$*"; }
ok() { printf '[OK]   %s\n' "$*"; }
die() { printf '[ERROR] %s\n' "$*" >&2; exit 1; }
has() { command -v "$1" >/dev/null 2>&1; }

sudo_cmd=()
if [ "$(id -u)" -ne 0 ] && has sudo; then
  sudo_cmd=(sudo)
fi

download() {
  if has curl; then
    curl -fsSL --connect-timeout 15 --max-time 900 -o "$2" -- "$1"
  elif has wget; then
    wget -q -T 30 -O "$2" -- "$1"
  else
    die 'curl or wget is required to download files'
  fi
}

apt_install() {
  has apt-get || return 1
  if [ "$(id -u)" -ne 0 ] && [ "${#sudo_cmd[@]}" -eq 0 ]; then
    die "apt-get is required to install $*, but sudo is unavailable"
  fi
  export DEBIAN_FRONTEND=noninteractive
  ${sudo_cmd[@]+"${sudo_cmd[@]}"} apt-get update
  ${sudo_cmd[@]+"${sudo_cmd[@]}"} apt-get install -y --no-install-recommends "$@"
}

# 1. Architecture check.
case "$(uname -s):$(uname -m)" in
  Linux:i386|Linux:i486|Linux:i586|Linux:i686) ;;
  *) die "This installer is for 32-bit x86 Linux only (got $(uname -s)/$(uname -m))" ;;
esac

# Download the source tree when the script runs standalone (for example from
# docs/public/install.sh) instead of inside an AstrBot checkout.
if [ ! -f "$SOURCE_DIR/requirements.txt" ]; then
  info 'AstrBot source not found; downloading source archive...'
  mkdir -p "$PREFIX/src"
  archive="$PREFIX/src/astrbot-source.tar.gz"
  download "$SOURCE_URL" "$archive" || die "Failed to download AstrBot source from $SOURCE_URL"
  tar -xzf "$archive" -C "$PREFIX/src"
  SOURCE_DIR="$(find "$PREFIX/src" -mindepth 1 -maxdepth 1 -type d | head -n 1 || true)"
  [ -n "$SOURCE_DIR" ] && [ -f "$SOURCE_DIR/requirements.txt" ] || die 'Source archive does not contain requirements.txt'
fi
[ -f "$SOURCE_DIR/requirements-i686.txt" ] || die "requirements-i686.txt not found in $SOURCE_DIR"

# 2. Build dependencies for CPython and native extensions (greenlet, PyYAML, cryptography).
if has dpkg; then
  missing=0
  for pkg in build-essential pkg-config perl ca-certificates \
    zlib1g-dev libssl-dev libffi-dev libbz2-dev libreadline-dev \
    libsqlite3-dev liblzma-dev uuid-dev libncurses5-dev libgdbm-dev tk-dev; do
    dpkg -s "$pkg" >/dev/null 2>&1 || missing=1
  done
  if [ "$missing" -eq 1 ]; then
    info 'Installing build dependencies...'
    apt_install \
      build-essential pkg-config perl ca-certificates \
      zlib1g-dev libssl-dev libffi-dev libbz2-dev libreadline-dev \
      libsqlite3-dev liblzma-dev uuid-dev libncurses5-dev libgdbm-dev tk-dev
  fi
elif ! has gcc || ! has make; then
  die 'gcc, make and Python development headers are required'
fi
if ! has wget && ! has curl; then
  apt_install wget || die 'wget or curl is required to download files'
fi

# 3. Build CPython 3.12 from source if not already present.
if [ -n "${ASTRBOT_PYTHON_BIN:-}" ]; then
  # Reuse a prebuilt i686 CPython (for example /opt/python/cp312-cp312 in the
  # manylinux2014_i686 image) instead of compiling from source.
  PYTHON="$ASTRBOT_PYTHON_BIN"
  [ -x "$PYTHON" ] || die "ASTRBOT_PYTHON_BIN is not executable: $PYTHON"
else
  PYTHON="$PREFIX/python3.12/bin/python3.12"
  if [ ! -x "$PYTHON" ]; then
    tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/astrbot-i686.XXXXXX")"
    trap 'rm -rf -- "$tmp_dir"' EXIT
    archive="$tmp_dir/Python-$PYTHON_VERSION.tgz"
    info "Downloading CPython $PYTHON_VERSION source..."
    if ! download "$PYTHON_MIRROR/$PYTHON_VERSION/Python-$PYTHON_VERSION.tgz" "$archive"; then
      info 'Mirror download failed; trying python.org...'
      download "https://www.python.org/ftp/python/$PYTHON_VERSION/Python-$PYTHON_VERSION.tgz" "$archive"
    fi
    tar -xzf "$archive" -C "$tmp_dir"
    info 'Compiling CPython (this takes ~10 minutes on i686)...'
    (
      cd "$tmp_dir/Python-$PYTHON_VERSION"
      ./configure --prefix="$PREFIX/python3.12" --with-ensurepip=install
      make -j"$(nproc 2>/dev/null || echo 2)"
      make install
    )
    rm -rf -- "$tmp_dir"
    trap - EXIT
  fi
fi
"$PYTHON" --version
"$PYTHON" -c 'import ssl, sqlite3, ctypes, lzma, bz2' || die 'CPython stdlib build is incomplete'

# 4. Rust toolchain. cryptography has no i686 wheel and is required by dashscope
# and mcp -> pyjwt[crypto], so it is compiled from source with maturin/Rust.
export CARGO_HOME="${CARGO_HOME:-$HOME/.cargo}"
export RUSTUP_HOME="${RUSTUP_HOME:-$HOME/.rustup}"
if [ ! -x "$CARGO_HOME/bin/rustc" ] && ! has rustc; then
  info 'Installing Rust toolchain (needed to build cryptography)...'
  tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/astrbot-i686.XXXXXX")"
  trap 'rm -rf -- "$tmp_dir"' EXIT
  rustup_mirror="${ASTRBOT_RUSTUP_MIRROR:-https://mirrors.ustc.edu.cn/rust-static}"
  rustup_target='i686-unknown-linux-gnu'
  if ! download "$rustup_mirror/rustup/dist/$rustup_target/rustup-init" "$tmp_dir/rustup-init"; then
    info 'Mirror download failed; trying static.rust-lang.org...'
    download "https://static.rust-lang.org/rustup/dist/$rustup_target/rustup-init" "$tmp_dir/rustup-init"
  fi
  chmod +x "$tmp_dir/rustup-init"
  RUSTUP_DIST_SERVER="$rustup_mirror" \
    RUSTUP_UPDATE_ROOT="$rustup_mirror/rustup" \
    "$tmp_dir/rustup-init" -y --no-modify-path --profile minimal
  rm -rf -- "$tmp_dir"
  trap - EXIT
fi
export PATH="$CARGO_HOME/bin:$PATH"
rustc --version || die 'Rust toolchain installation failed'

# 5. OpenSSL headers for cryptography. cryptography 46 requires OpenSSL >= 1.1.1e;
# many 32-bit distros (e.g. Ubuntu 18.04 ships 1.1.1) are older, so build a
# static OpenSSL into the prefix in that case.
OPENSSL_VERSION="${ASTRBOT_OPENSSL_VERSION:-3.0.22}"
if [ -n "${ASTRBOT_OPENSSL_DIR:-}" ]; then
  export OPENSSL_DIR="$ASTRBOT_OPENSSL_DIR"
  export OPENSSL_STATIC=1
elif ! pkg-config --atleast-version=1.1.1e openssl 2>/dev/null; then
  OPENSSL_DIR="$PREFIX/openssl"
  export OPENSSL_DIR
  export OPENSSL_STATIC=1
  if [ ! -f "$OPENSSL_DIR/include/openssl/ssl.h" ]; then
    info "Building static OpenSSL $OPENSSL_VERSION for cryptography..."
    tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/astrbot-i686.XXXXXX")"
    trap 'rm -rf -- "$tmp_dir"' EXIT
    archive="$tmp_dir/openssl-$OPENSSL_VERSION.tar.gz"
    openssl_mirror="${ASTRBOT_OPENSSL_MIRROR:-https://www.openssl.org/source}"
    download "$openssl_mirror/openssl-$OPENSSL_VERSION.tar.gz" "$archive" \
      || die "Failed to download OpenSSL $OPENSSL_VERSION from $openssl_mirror"
    tar -xzf "$archive" -C "$tmp_dir"
    (
      cd "$tmp_dir/openssl-$OPENSSL_VERSION"
      ./config no-shared no-ssl2 no-ssl3 -fPIC \
        --prefix="$OPENSSL_DIR" --openssldir="$OPENSSL_DIR" no-tests
      make -j"$(nproc 2>/dev/null || echo 2)"
      make install_sw
    )
    rm -rf -- "$tmp_dir"
    trap - EXIT
  fi
fi

# 6. Virtual environment.
VENV="$PREFIX/venv"
if [ ! -x "$VENV/bin/python" ]; then
  "$PYTHON" -m venv "$VENV"
fi
export PIP_INDEX_URL
"$VENV/bin/python" -m pip install --upgrade pip setuptools wheel

# 7. Filter out requirements with no i686 build and apply i686 version pins.
# Constraints can pin versions but cannot exclude packages, so drop those lines
# and trim markitdown extras that pull pandas.
RUNTIME_REQS="$PREFIX/requirements-i686-runtime.txt"
grep -Ev '^[[:space:]]*(faiss-cpu|pandas|ormsgpack|silk-python|rank-bm25|reportlab|pillow)[[:space:]]*([<>=!~;]|$)' \
  "$SOURCE_DIR/requirements.txt" \
  | sed 's/markitdown-no-magika\[docx,xls,xlsx\]/markitdown-no-magika[docx]/' > "$RUNTIME_REQS"
if [ "$WITH_PILLOW" -eq 1 ] && has apt-get; then
  ${sudo_cmd[@]+"${sudo_cmd[@]}"} apt-get install -y --no-install-recommends \
    libjpeg-dev libfreetype6-dev zlib1g-dev || true
fi
info 'Installing Python dependencies...'
"$VENV/bin/python" -m pip install -r "$RUNTIME_REQS" -c "$SOURCE_DIR/requirements-i686.txt"
if [ "$WITH_PILLOW" -eq 1 ]; then
  info 'Building Pillow from source...'
  "$VENV/bin/python" -m pip install --no-binary=pillow pillow
fi

# 8. Install AstrBot itself without re-resolving the filtered dependencies.
"$VENV/bin/python" -m pip install --no-deps "$SOURCE_DIR"
ok "AstrBot installed to $VENV/bin/astrbot"
printf '\nRun AstrBot with:\n  %s/astrbot init\n  %s/astrbot run\n' "$VENV/bin" "$VENV/bin"
