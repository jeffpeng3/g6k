# G6K optimized CPU fork

This repository is a fork of [`fplll/g6k`](https://github.com/fplll/g6k) at
commit `c71e084`, with CPU-only single-thread optimizations and compatibility
fixes for clang-20 / aarch64.

The full source diff against upstream `c71e084` is kept in
[`cpu-clang20.patch`](cpu-clang20.patch).

## Changes

- aarch64 / clang compatibility fixes in SIMD and hash-table code.
- Single-thread fast paths that skip mutex and atomic overhead in:
  - `UidHashTable`
  - `Siever` global best-lift update
  - `bgj1` replacement locking
  - `threadsafe_rng`
- `setup.py` honors `G6K_LDFLAGS`.
- `g6k/algorithms/workout.py` uses builtin `range`.

The intended workload is one worker process pinned to one CPU core, using
`sieve=bgj1`, `threads=1` and optionally `screen_f=16` in the SVP Challenge
framework.

## Requirements

- Python 3 with `Cython`, `numpy`, and `fpylll` available.
- A C++11 compiler; clang-20 is used by the build script when available.
- Autotools (`autoreconf`), `make`, GNU MP (`libgmp`) development files.
- `six` (listed in `requirements.txt`) for the upstream scripts.

Install the Python requirements (with `fpylll` already available or installed
separately according to the upstream instructions):

```bash
python3 -m venv .venv
source .venv/bin/activate
python -m pip install -U pip
python -m pip install -r requirements.txt
# fpylll must be importable in this environment
```

## Build

From a fresh clone:

```bash
chmod +x scripts/build_cpu_clang.sh
PYTHON="$PWD/.venv/bin/python" scripts/build_cpu_clang.sh
```

The script auto-detects `clang-20` / `clang++-20` and falls back to
`clang` / `clang++`. It selects `-mcpu=native` on aarch64 and `-march=native`
on x86_64. Override `CC`, `CXX`, `PYTHON`, `JOBS` or `G6K_LDFLAGS` through the
environment when needed.

Smoke test:

```bash
.venv/bin/python - <<'PY'
from fpylll import IntegerMatrix
from g6k import Siever, SieverParams
A = IntegerMatrix.random(20, "qary", k=10, bits=10)
g = Siever(A, SieverParams(threads=1), seed=1)
g.initialize_local(0, 0, 20)
g()
print("sieve ok:", g.db_size())
PY
```

Run the upstream test suite after installing `pytest`:

```bash
.venv/bin/python -m pytest tests/test_svp_challenge.py -q
```

For a manual build, apply the same steps as above:

```bash
autoreconf -i
CC=clang-20 CXX=clang++-20 \
  CXXFLAGS="-std=c++11 -Ofast -mcpu=native -funroll-loops -fomit-frame-pointer -fno-plt -fno-semantic-interposition -fvisibility=hidden -ffunction-sections -fdata-sections -fno-math-errno -fno-trapping-math -fno-stack-protector -DNDEBUG -w" \
  ./configure --enable-native --enable-templated-dim --with-max-sieving-dim=128
make -j"$(nproc)"
G6K_LDFLAGS="-fuse-ld=lld-20 -Wl,--gc-sections" \
  python setup.py build_ext --inplace --force
```

Generated files such as `configure`, `Makefile`, `kernel/.libs`, `*.so` and
`g6k.pc` are ignored by git and are not part of the repository.
