#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

PYTHON="${PYTHON:-python3}"
JOBS="${JOBS:-$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 4)}"

find_tool() {
  for name in "$@"; do
    if command -v "$name" >/dev/null 2>&1; then
      command -v "$name"
      return 0
    fi
  done
  return 1
}

if [[ -z "${CC:-}" ]]; then
  CC="$(find_tool clang-20 clang)" || {
    echo "error: clang not found; set CC explicitly" >&2
    exit 1
  }
fi
if [[ -z "${CXX:-}" ]]; then
  CXX="$(find_tool clang++-20 clang++)" || {
    echo "error: clang++ not found; set CXX explicitly" >&2
    exit 1
  }
fi

export CC CXX
if ! "$PYTHON" -c "import Cython, numpy" >/dev/null 2>&1; then
  echo "error: $PYTHON must provide Cython and numpy" >&2
  exit 1
fi

ARCH="$(uname -m)"
case "$ARCH" in
  aarch64|arm64)
    CPU_FLAG="-mcpu=native"
    ;;
  x86_64|amd64)
    CPU_FLAG="-march=native"
    ;;
  *)
    echo "error: unsupported architecture $ARCH; set CPU_FLAG manually by editing this script" >&2
    exit 1
    ;;
esac

OPT_FLAGS="-std=c++11 -Ofast $CPU_FLAG -funroll-loops -fomit-frame-pointer -fno-plt -fno-semantic-interposition -fvisibility=hidden -ffunction-sections -fdata-sections -fno-math-errno -fno-trapping-math -fno-stack-protector -DNDEBUG -w"

if [[ -z "${G6K_LDFLAGS:-}" ]]; then
  if command -v lld-20 >/dev/null 2>&1; then
    G6K_LDFLAGS="-fuse-ld=lld-20 -Wl,--gc-sections"
  elif command -v ld.lld >/dev/null 2>&1; then
    G6K_LDFLAGS="-fuse-ld=lld -Wl,--gc-sections"
  else
    G6K_LDFLAGS="-Wl,--gc-sections"
  fi
fi

echo "==> compiler: $CXX ($ARCH)"
echo "==> python:   $PYTHON"
echo "==> flags:    $OPT_FLAGS"

if [[ ! -e configure ]]; then
  autoreconf -i
fi

CC="$CC" CXX="$CXX" CXXFLAGS="$OPT_FLAGS" \
  ./configure --enable-native --enable-templated-dim --with-max-sieving-dim=128

make -j"$JOBS"

G6K_LDFLAGS="$G6K_LDFLAGS" "$PYTHON" setup.py build_ext --inplace --force

echo "==> built: $ROOT/g6k"
echo "==> test:  $PYTHON -c 'from g6k import Siever; print(Siever)'"
