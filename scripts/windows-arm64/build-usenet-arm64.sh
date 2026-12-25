#!/usr/bin/env bash
# Builds nuvio-usenet-windows-arm64.exe, the Usenet engine sidecar, for Windows on ARM64.
#
# Upstream (NuvioMedia/nuvio-usenet-engine) publishes desktop sidecars for windows-x64,
# linux-x64 and macOS only, so the app skips Usenet on Windows ARM64. This cross-compiles
# the same source from Linux: RapidYenc with llvm-mingw for aarch64, then the Go engine
# with cgo. The source is the one whose digest names the release the app pins
# (usenetEngineRelease in composeApp/build.gradle.kts).
#
# Needs: git, go >= 1.24, cmake, ninja, python3, and llvm-mingw at /opt/llvm-mingw
# (build-engine-arm64.sh installs it).
#
# Usage: scripts/windows-arm64/build-usenet-arm64.sh [output.exe]
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
output="${1:-${repo_root}/composeApp/src/desktopMain/native/windows/arm64/nuvio-usenet.exe}"
cc=/opt/llvm-mingw/bin/aarch64-w64-mingw32-clang
cxx=/opt/llvm-mingw/bin/aarch64-w64-mingw32-clang++
[[ -x "${cc}" ]] || { echo "llvm-mingw not found at /opt/llvm-mingw (run build-engine-arm64.sh first)." >&2; exit 1; }

release="$(sed -nE 's/^val usenetEngineRelease = "usenet-desktop-([0-9a-f]+)"/\1/p' "${repo_root}/composeApp/build.gradle.kts")"
[[ -n "${release}" ]] || { echo "usenetEngineRelease not found in composeApp/build.gradle.kts." >&2; exit 1; }

work="${NUVIO_USENET_WORKDIR:-$(mktemp -d)}"
src="${work}/nuvio-usenet-engine"
[[ -d "${src}/.git" ]] || git clone --quiet https://github.com/NuvioMedia/nuvio-usenet-engine.git "${src}"

# Find the commit whose source digest names the pinned release.
digest_of() { (cd "${src}" && python3 -I -c 'import sys; sys.path.insert(0, "scripts"); from check_prebuilts import source_digest; print(source_digest()[:16])'); }
found=""
for commit in $(git -C "${src}" rev-list -n 200 origin/HEAD); do
  git -C "${src}" -c advice.detachedHead=false checkout --quiet "${commit}"
  if [[ "$(digest_of 2>/dev/null)" == "${release}" ]]; then found="${commit}"; break; fi
done
[[ -n "${found}" ]] || { echo "No nuvio-usenet-engine commit has source digest ${release}." >&2; exit 1; }
echo "Building nuvio-usenet-engine ${found} (release usenet-desktop-${release}) for Windows aarch64"

# RapidYenc, static, for aarch64 Windows (NEON). Two cross-compile fixes, build-only:
# - it includes <Windows.h>; MinGW headers are lowercase and Linux is case-sensitive.
# - its platform check treats any _WIN64 without _M_ARM64 as x64; clang targeting
#   aarch64-w64-mingw32 sets __aarch64__ but not the MSVC-only _M_ARM64.
shim="${work}/include-shim"
mkdir -p "${shim}"
printf '#include <windows.h>\n' > "${shim}/Windows.h"
flags="-I${shim} -D_M_ARM64=1"
build="${work}/rapidyenc-aarch64"
cmake -S "${src}/third_party/rapidyenc-native" -B "${build}" -G Ninja \
  -DCMAKE_SYSTEM_NAME=Windows -DCMAKE_SYSTEM_PROCESSOR=aarch64 \
  -DCMAKE_C_COMPILER="${cc}" -DCMAKE_CXX_COMPILER="${cxx}" \
  -DCMAKE_C_FLAGS="${flags}" -DCMAKE_CXX_FLAGS="${flags}" \
  -DCMAKE_BUILD_TYPE=Release -DCMAKE_POLICY_VERSION_MINIMUM=3.5 -DTARGET_ARCH=aarch64 \
  -DDISABLE_SHARED=ON -DDISABLE_TOOL=ON -DDISABLE_CRC=ON >/dev/null
cmake --build "${build}" --target rapidyenc_static -j 4 >"${build}.log" 2>&1 || { cat "${build}.log" >&2; exit 1; }
archive="${build}/rapidyenc_static/librapidyenc.a"

# The vendored cgo wrapper has no windows/arm64 line; add one through a build overlay,
# linking libc++ statically so the exe needs only Windows system DLLs.
cgo="${src}/third_party/rapidyenc/cgo.go"
anchor="$(grep -m1 '^#cgo windows,amd64 LDFLAGS:' "${cgo}")"
[[ -n "${anchor}" ]] || { echo "${cgo} has no windows,amd64 cgo line; review this script." >&2; exit 1; }
python3 -I - "${cgo}" "${work}/cgo.go" "${archive}" "${anchor}" <<'PY'
import sys
src, dst, archive, anchor = sys.argv[1:5]
text = open(src).read()
line = f"#cgo windows,arm64 LDFLAGS: {archive} -static -lc++ -lunwind"
open(dst, "w").write(text.replace(anchor, anchor + "\n" + line, 1))
PY
printf '{"Replace": {"%s": "%s"}}\n' "${cgo}" "${work}/cgo.go" > "${work}/overlay.json"

exe="${work}/nuvio-usenet-windows-arm64.exe"
(cd "${src}" && GOOS=windows GOARCH=arm64 CGO_ENABLED=1 GOTOOLCHAIN="${GOTOOLCHAIN:-auto}" CC="${cc}" CXX="${cxx}" \
  go build -trimpath -buildvcs=false -overlay="${work}/overlay.json" \
  -ldflags="-s -w -buildid=" -o "${exe}" ./cmd/nuvio-usenet)

machine="$(python3 -I -c 'import struct,sys; d=open(sys.argv[1],"rb").read(); o=struct.unpack_from("<I",d,0x3C)[0]; print(hex(struct.unpack_from("<H",d,o+4)[0]))' "${exe}")"
[[ "${machine}" == 0xaa64 ]] || { echo "Usenet engine is not ARM64 (${machine})." >&2; exit 1; }
imports="$(/opt/llvm-mingw/bin/llvm-objdump -p "${exe}" | sed -nE 's/.*DLL Name: (.*)/\1/p' | sort -u)"
echo "Imports: $(echo ${imports})"
if grep -qiE '^lib(c\+\+|unwind|stdc\+\+|gcc|winpthread)' <<<"${imports}"; then
  echo "The exe needs a MinGW runtime DLL that Windows does not have." >&2
  exit 1
fi
mkdir -p "$(dirname "${output}")"
cp "${exe}" "${output}"
echo "Built ${output}"
