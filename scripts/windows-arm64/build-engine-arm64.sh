#!/usr/bin/env bash
# Builds nuvio_engine.dll (the P2P/torrent engine) for Windows on ARM64.
#
# Upstream bundles only an x64 build of NuvioMedia/nuvio-engine. Its own Windows build
# script already supports aarch64, so this runs that script for aarch64, at the engine
# version the app's JVM bindings expect (libs/nuvio-engine-jvm-<version>.jar).
#
# Runs on Linux (x86_64 or arm64). Needs sudo for /opt/llvm-mingw and /source, which the
# upstream script expects, plus: git, curl, cmake >= 3.24, ninja, perl, python3, bzip2.
#
# Usage: scripts/windows-arm64/build-engine-arm64.sh [output.dll]
set -euo pipefail

LLVM_MINGW_VERSION=20260407
declare -A LLVM_MINGW_SHA256=(
  [x86_64]=c39aeb4823bbc89ce2a40820964a114614a524c2cb7be1e3dafd16f780fa39b1
  [aarch64]=a7d68599e828d6bb61e2397bbef43e7a69a5b9c38ee7eec642e05d16b17f3f36
)

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
output="${1:-${repo_root}/composeApp/src/desktopMain/native/windows/arm64/nuvio_engine.dll}"
sudo_cmd=""; [[ "$(id -u)" != 0 ]] && sudo_cmd="sudo"

engine_version="$(sed -nE 's/.*libs\/nuvio-engine-jvm-([0-9]+\.[0-9]+\.[0-9]+)\.jar.*/\1/p' "${repo_root}/composeApp/build.gradle.kts" | head -1)"
if [[ -z "${engine_version}" ]]; then
  echo "Could not find the nuvio-engine-jvm version in composeApp/build.gradle.kts." >&2
  exit 1
fi
echo "Building nuvio-engine v${engine_version} for Windows aarch64"

host_arch="$(uname -m)"; [[ "${host_arch}" == arm64 ]] && host_arch=aarch64
if [[ ! -x /opt/llvm-mingw/bin/aarch64-w64-mingw32-clang ]]; then
  archive="$(mktemp)"
  curl --fail --location --retry 3 --silent --show-error --output "${archive}" \
    "https://github.com/mstorsjo/llvm-mingw/releases/download/${LLVM_MINGW_VERSION}/llvm-mingw-${LLVM_MINGW_VERSION}-ucrt-ubuntu-22.04-${host_arch}.tar.xz"
  echo "${LLVM_MINGW_SHA256[${host_arch}]}  ${archive}" | sha256sum --check --strict
  ${sudo_cmd} mkdir -p /opt/llvm-mingw
  ${sudo_cmd} tar -xJf "${archive}" --strip-components=1 -C /opt/llvm-mingw
  rm -f "${archive}"
fi

work="${NUVIO_ENGINE_WORKDIR:-$(mktemp -d)}"
src="${work}/nuvio-engine"
if [[ ! -d "${src}/.git" ]]; then
  # CI restores a dependency cache into ${src}/platform/windows/.deps before this runs,
  # and git will not clone into a non-empty folder: clone beside it, then move the cache in.
  clone="${src}.clone.$$"
  git -c advice.detachedHead=false clone --quiet --depth 1 --branch "v${engine_version}" \
    https://github.com/NuvioMedia/nuvio-engine.git "${clone}"
  if [[ -d "${src}/platform/windows/.deps" ]]; then
    mkdir -p "${clone}/platform/windows"
    mv "${src}/platform/windows/.deps" "${clone}/platform/windows/.deps"
  fi
  if [[ -e "${src}" ]]; then
    mv "${src}" "${src}.stale.$$"
  fi
  mv "${clone}" "${src}"
fi
# A reused checkout may be at an older engine version: always build the pinned tag.
if [[ "$(git -C "${src}" describe --tags --exact-match 2>/dev/null)" != "v${engine_version}" ]]; then
  git -C "${src}" fetch --quiet --depth 1 origin tag "v${engine_version}"
  git -C "${src}" -c advice.detachedHead=false checkout --quiet "v${engine_version}"
fi

# Boost's own download host is sometimes unreachable; seed the same archive from the
# SourceForge mirror. The upstream script verifies its SHA-256 either way.
deps="${src}/platform/windows/.deps/downloads"
mkdir -p "${deps}"
if [[ ! -f "${deps}/boost_1_86_0.tar.bz2" ]] && ! curl --fail --silent --head --output /dev/null https://archives.boost.io/; then
  curl --fail --location --silent --show-error --output "${deps}/boost_1_86_0.tar.bz2" \
    https://sourceforge.net/projects/boost/files/boost/1.86.0/boost_1_86_0.tar.bz2/download || true
fi
# Same for the Perl module OpenSSL's build needs (also SHA-256 checked upstream).
if [[ ! -f "${deps}/Text-Template-1.61.tar.gz" ]] && ! curl --fail --silent --head --output /dev/null https://cpan.metacpan.org/; then
  curl --fail --location --silent --show-error --output "${deps}/Text-Template-1.61.tar.gz" \
    https://www.cpan.org/authors/id/M/MS/MSCHOUT/Text-Template-1.61.tar.gz || true
fi

# The upstream script hardcodes /source as the engine checkout.
if [[ -e /source && "$(readlink -f /source)" != "$(readlink -f "${src}")" ]]; then
  echo "/source already exists and is not this engine checkout; move it away first." >&2
  exit 1
fi
${sudo_cmd} ln -sfn "${src}" /source
trap '${sudo_cmd} rm -f /source' EXIT

(cd /source && bash scripts/build-windows-package-in-container.sh aarch64)

dll="${src}/platform/windows/build/aarch64/package/nuvio-engine-windows-aarch64/bin/nuvio_engine.dll"
machine="$(python3 -c 'import struct,sys; d=open(sys.argv[1],"rb").read(); o=struct.unpack_from("<I",d,0x3C)[0]; print(hex(struct.unpack_from("<H",d,o+4)[0]))' "${dll}")"
[[ "${machine}" == 0xaa64 ]] || { echo "Engine DLL is not ARM64 (${machine})." >&2; exit 1; }
mkdir -p "$(dirname "${output}")"
cp "${dll}" "${output}"
echo "Built ${output}"
