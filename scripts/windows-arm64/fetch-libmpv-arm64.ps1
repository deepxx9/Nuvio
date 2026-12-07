<#
.SYNOPSIS
  Downloads an ARM64 libmpv-2.dll for building Nuvio on Windows on ARM.

.DESCRIPTION
  The libmpv bundled in this repository (Git LFS) is x64. This fetches the newest
  "mpv-dev-aarch64" build from shinchiro/mpv-winbuild-cmake and extracts its DLLs.
  Then build with:
    .\gradlew.bat :composeApp:run "-Pnuvio.windows.libmpv.runtimeDir=<OutDir>"

.PARAMETER OutDir
  Folder to put libmpv-2.dll in. Default: build\libmpv-arm64 under the repository.
#>
param(
  [string]$OutDir = (Join-Path $PSScriptRoot "..\..\build\libmpv-arm64")
)
$ErrorActionPreference = 'Stop'

$headers = @{ 'User-Agent' = 'nuvio-arm64-build'; 'Accept' = 'application/vnd.github+json' }
if ($env:GITHUB_TOKEN) { $headers['Authorization'] = "Bearer $env:GITHUB_TOKEN" }

$release = Invoke-RestMethod -Headers $headers -Uri 'https://api.github.com/repos/shinchiro/mpv-winbuild-cmake/releases/latest'
$asset = $release.assets | Where-Object { $_.name -like 'mpv-dev-aarch64-*.7z' } | Select-Object -First 1
if (-not $asset) { throw "No mpv-dev-aarch64 asset in shinchiro/mpv-winbuild-cmake release $($release.tag_name)." }

$tmp = Join-Path ([IO.Path]::GetTempPath()) ("libmpv-arm64-" + [guid]::NewGuid())
New-Item -ItemType Directory -Force -Path $tmp | Out-Null
$archive = Join-Path $tmp $asset.name
Write-Host "Downloading $($asset.name) ($($release.tag_name))"
Invoke-WebRequest -Headers $headers -Uri $asset.browser_download_url -OutFile $archive

# tar.exe on Windows 11 (libarchive) reads 7z; fall back to 7-Zip if present.
$extract = Join-Path $tmp 'x'
New-Item -ItemType Directory -Force -Path $extract | Out-Null
& tar.exe -xf $archive -C $extract
if ($LASTEXITCODE -ne 0) {
  $sevenZip = (Get-Command 7z.exe -ErrorAction SilentlyContinue).Source
  if (-not $sevenZip) { throw 'Could not extract the .7z: install 7-Zip or use Windows 11 tar.exe.' }
  & $sevenZip x -y "-o$extract" $archive | Out-Null
}

$dll = Get-ChildItem -Recurse -Path $extract -Filter 'libmpv-2.dll' | Select-Object -First 1
if (-not $dll) { throw 'libmpv-2.dll was not found in the archive.' }

# Check the PE machine field is ARM64 (0xAA64).
$bytes = [IO.File]::ReadAllBytes($dll.FullName)
$pe = [BitConverter]::ToInt32($bytes, 0x3C)
$machine = [BitConverter]::ToUInt16($bytes, $pe + 4)
if ($machine -ne 0xAA64) { throw ('libmpv-2.dll is not ARM64 (machine 0x{0:X4}).' -f $machine) }

New-Item -ItemType Directory -Force -Path $OutDir | Out-Null
Get-ChildItem -Path $dll.DirectoryName -Filter '*.dll' | Copy-Item -Destination $OutDir -Force
Remove-Item -Recurse -Force $tmp
$resolved = (Resolve-Path $OutDir).Path
Write-Host "ARM64 libmpv ready in $resolved"
if ($env:GITHUB_ENV) { "LIBMPV_ARM64_DIR=$resolved" | Out-File -FilePath $env:GITHUB_ENV -Encoding utf8 -Append }
