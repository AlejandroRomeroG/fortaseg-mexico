#!/bin/bash
# Rebuild the pinned, project-local JAGS runtime for the LoTTA pilot on macOS.
# Requires the Command Line Tools and a working Fortran compiler.
set -euo pipefail
lotta_root="$(pwd)"
test -d "$lotta_root/Datos/model_inputs"
lotta_build="$lotta_root/tmp/lotta_runtime_build_2026_10_05"
lotta_runtime="$lotta_build/jags_runtime"
lotta_archive="$lotta_build/JAGS-4.3.2.tar.gz"
lotta_url='https://downloads.sourceforge.net/project/mcmc-jags/JAGS/4.x/Source/JAGS-4.3.2.tar.gz'
lotta_sha='871f556af403a7c2ce6a0f02f15cf85a572763e093d26658ebac55c4ab472fc8'
mkdir -p "$lotta_build"
if [ ! -f "$lotta_archive" ]; then
  curl --fail --location "$lotta_url" --output "$lotta_archive"
fi
lotta_actual_sha="$(shasum -a 256 "$lotta_archive" | awk '{print $1}')"
test "$lotta_actual_sha" = "$lotta_sha"

lotta_fc="${LOTTA_FORTRAN:-}"
if [ -z "$lotta_fc" ]; then
  lotta_fc="$(command -v gfortran || true)"
fi
if [ -z "$lotta_fc" ] && [ -x /opt/homebrew/Cellar/gcc/16.2.0/bin/gfortran-16 ]; then
  lotta_fc=/opt/homebrew/Cellar/gcc/16.2.0/bin/gfortran-16
fi
if [ -z "$lotta_fc" ]; then
  echo 'Provide a working Fortran compiler through LOTTA_FORTRAN.' >&2
  exit 1
fi
lotta_sdk="$(xcrun --show-sdk-path)"
if [ ! -d "$lotta_build/JAGS-4.3.2" ]; then
  tar -xzf "$lotta_archive" -C "$lotta_build"
fi
cd "$lotta_build/JAGS-4.3.2"
./configure --prefix="$lotta_runtime" \
  --with-blas='-framework Accelerate' --with-lapack='-framework Accelerate' \
  CC=clang CXX=clang++ F77="$lotta_fc" FC="$lotta_fc" \
  CXXFLAGS="-O2 -std=c++11 -isystem $lotta_sdk/usr/include/c++/v1 -isysroot $lotta_sdk" \
  > "$lotta_build/jags_configure_rebuild.log" 2>&1
make -j6 > "$lotta_build/jags_make_rebuild.log" 2>&1
make install > "$lotta_build/jags_install_rebuild.log" 2>&1
PKG_CONFIG_PATH="$lotta_runtime/lib/pkgconfig" pkg-config --modversion jags
printf 'exit\n' | "$lotta_runtime/bin/jags"
