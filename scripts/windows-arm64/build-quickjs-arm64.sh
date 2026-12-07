#!/usr/bin/env bash
# Builds libquickjs.dll for Windows on ARM64 (jni/windows_aarch64), which quickjs-kt
# does not publish. Cross-compiles from Linux, macOS or WSL with Zig.
#
# Needs: git, cmake, ninja, python3 (Zig is installed with pip if missing) and a JDK
# (only its jni.h is used).
#
# Usage: scripts/windows-arm64/build-quickjs-arm64.sh [output.dll]
set -euo pipefail

QUICKJS_KT_VERSION="1.0.15"   # keep in step with quickjsKt in gradle/libs.versions.toml
ZIG_VERSION="0.17.1"

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
output="${1:-${repo_root}/composeApp/src/desktopMain/native/windows/arm64/libquickjs.dll}"
work="$(mktemp -d)"
trap 'rm -rf "${work}"' EXIT

catalog_version="$(sed -nE 's/^quickjsKt = "([^"]+)"/\1/p' "${repo_root}/gradle/libs.versions.toml")"
if [[ "${catalog_version}" != "${QUICKJS_KT_VERSION}" ]]; then
  echo "quickjs-kt is ${catalog_version} in libs.versions.toml but this script builds ${QUICKJS_KT_VERSION}." >&2
  echo "Update QUICKJS_KT_VERSION (and check the patches below still apply)." >&2
  exit 1
fi

# Zig: use one on PATH, else a pinned copy from PyPI.
if ! command -v zig >/dev/null 2>&1; then
  python3 -m venv "${work}/venv"
  "${work}/venv/bin/pip" install --quiet "ziglang==${ZIG_VERSION}"
  mkdir -p "${work}/bin"
  printf '#!/bin/sh\nexec "%s" -m ziglang "$@"\n' "${work}/venv/bin/python" > "${work}/bin/zig"
  chmod +x "${work}/bin/zig"
  export PATH="${work}/bin:${PATH}"
fi

# JNI headers for a Windows target: jni.h is platform independent; jni_md.h is the
# Windows one from OpenJDK (src/java.base/windows/native/include/jni_md.h).
java_home="${JAVA_HOME:-$(dirname "$(dirname "$(readlink -f "$(command -v javac)")")")}"
jdk="${work}/jdk-win"
mkdir -p "${jdk}/include/win32"
cp "${java_home}"/include/*.h "${jdk}/include/"
cat > "${jdk}/include/win32/jni_md.h" <<'H'
#ifndef _JAVASOFT_JNI_MD_H_
#define _JAVASOFT_JNI_MD_H_
#define JNIEXPORT __declspec(dllexport)
#define JNIIMPORT __declspec(dllimport)
#define JNICALL __stdcall
typedef long jint;
typedef __int64 jlong;
typedef signed char jbyte;
#endif
H
touch "${jdk}/include/win32/jawt_md.h"

git -c advice.detachedHead=false clone --quiet --depth 1 --branch "v${QUICKJS_KT_VERSION}" https://github.com/dokar3/quickjs-kt.git "${work}/src"
git -C "${work}/src" -c advice.detachedHead=false submodule update --quiet --init --depth 1
native="${work}/src/quickjs/native"

# Patch 1: a windows_aarch64 target next to windows_x64.
sed 's/x86_64-windows-gnu/aarch64-windows-gnu/g; s/"x86_64"/"aarch64"/; s/-fno-sanitize=undefined)/-fno-sanitize=undefined -Wno-date-time)/' \
  "${native}/cmake/zig-toolchain-windows_x64.cmake" > "${native}/cmake/zig-toolchain-windows_aarch64.cmake"
python3 - "${native}/CMakeLists.txt" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
for old, new in [
    ('elseif (TARGET_PLATFORM STREQUAL "windows_x64")',
     'elseif (TARGET_PLATFORM STREQUAL "windows_x64" OR TARGET_PLATFORM STREQUAL "windows_aarch64")'),
    ('"${CURRENT_DIR}/cmake/zig-toolchain-windows_x64.cmake"',
     '"${CURRENT_DIR}/cmake/zig-toolchain-${TARGET_PLATFORM}.cmake"'),
]:
    assert s.count(old) == 1, old
    s = s.replace(old, new)
open(p, "w").write(s)
PY
# Patch 2: the bundled winpthreads emits an x86_64-only SEH handler table; on ARM64 it
# references a symbol the MinGW runtime does not provide.
sed -i.bak 's/#ifdef __SEH__/#if defined(__SEH__) \&\& defined(__x86_64__)/' "${native}/winpthreads/src/thread.c"

cmake -S "${native}" -B "${work}/build" -G Ninja \
  -DTARGET_PLATFORM=windows_aarch64 \
  -DLIBRARY_TYPE=shared \
  -DPLATFORM_JAVA_HOME="${jdk}" \
  -DCMAKE_BUILD_TYPE=MinSizeRel >/dev/null
ninja -C "${work}/build" >/dev/null

dll="${work}/build/libquickjs.dll"
machine="$(python3 -c 'import struct,sys; d=open(sys.argv[1],"rb").read(); o=struct.unpack_from("<I",d,0x3C)[0]; print(hex(struct.unpack_from("<H",d,o+4)[0]))' "${dll}")"
if [[ "${machine}" != "0xaa64" ]]; then
  echo "Built DLL is not ARM64 (machine ${machine})." >&2
  exit 1
fi
mkdir -p "$(dirname "${output}")"
cp "${dll}" "${output}"
echo "Built ${output}"
