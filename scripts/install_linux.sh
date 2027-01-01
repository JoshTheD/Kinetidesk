#!/usr/bin/env bash
set -euo pipefail

# KinetiDesk Linux Universal Installer
# Automatically detects Arch Linux, CachyOS, EndeavourOS, Manjaro, Fedora, openSUSE,
# Debian/Ubuntu, NixOS/Void/other distros and installs the best matching package.

REPO="JoshTheD/Kinetidesk"
VERSION="${1:-latest}"

if [ "$VERSION" = "latest" ]; then
  API_URL="https://api.github.com/repos/${REPO}/releases/latest"
else
  API_URL="https://api.github.com/repos/${REPO}/releases/tags/${VERSION}"
fi

if ! command -v curl >/dev/null 2>&1; then
  echo "Error: curl is required." >&2
  exit 1
fi

echo "▸ Detecting Linux distribution..."
OS_ID=""
OS_LIKE=""
OS_NAME="Linux"
if [ -r /etc/os-release ]; then
  # shellcheck disable=SC1091
  . /etc/os-release
  OS_ID="${ID:-}"
  OS_LIKE="${ID_LIKE:-}"
  OS_NAME="${PRETTY_NAME:-$OS_ID}"
fi
echo "  Detected: ${OS_NAME} (session: ${XDG_SESSION_TYPE:-unknown}, desktop: ${XDG_CURRENT_DESKTOP:-unknown})"

echo "▸ Fetching release metadata from ${REPO}..."
RELEASE_JSON="$(curl -fsSL "$API_URL")"
TAG="$(printf '%s' "$RELEASE_JSON" | python3 -c "import sys,json; print(json.load(sys.stdin)['tag_name'])" 2>/dev/null || \
       printf '%s' "$RELEASE_JSON" | sed -n 's/.*"tag_name": *"\([^"]*\)".*/\1/p' | head -n 1)"

if [ -z "$TAG" ]; then
  echo "Error: could not resolve latest release tag." >&2
  exit 1
fi
VER="${TAG#v}"
BASE_URL="https://github.com/${REPO}/releases/download/${TAG}"
TMPDIR="$(mktemp -d)"
trap 'rm -rf "$TMPDIR"' EXIT

install_tarball() {
  local pkg="KinetiDesk-v${VER}-Linux-x64.tar.gz"
  echo "▸ Downloading portable archive ${pkg}..."
  curl -fL --progress-bar "${BASE_URL}/${pkg}" -o "${TMPDIR}/${pkg}"
  local install_dir="${HOME}/.local/opt/kinetidesk"
  rm -rf "$install_dir"
  mkdir -p "$install_dir" "${HOME}/.local/bin" "${HOME}/.local/share/applications"
  tar -xzf "${TMPDIR}/${pkg}" -C "$install_dir" --strip-components=1
  ln -sf "${install_dir}/kinetidesk-desktop" "${HOME}/.local/bin/kinetidesk"
  cat > "${HOME}/.local/share/applications/kinetidesk.desktop" <<EOF
[Desktop Entry]
Name=KinetiDesk
Comment=Live GIF & HTML5 wallpaper studio inspired by Wallpaper Engine
Exec=${HOME}/.local/bin/kinetidesk --ozone-platform-hint=auto %U
Terminal=false
Type=Application
Categories=Utility;Graphics;
StartupWMClass=KinetiDesk
EOF
  echo "✓ Installed KinetiDesk ${TAG} to ${install_dir}"
  echo "  Run with: ~/.local/bin/kinetidesk"
}

case " ${OS_ID} ${OS_LIKE} " in
  *" arch "*|*" cachyos "*|*" endeavouros "*|*" manjaro "*|*" garuda "*|*" steamos "*|*" artix "*)
    PKG="KinetiDesk-v${VER}-Linux-x64.pacman"
    echo "▸ Arch-based distro detected — installing native .pacman package..."
    if curl -fL --progress-bar "${BASE_URL}/${PKG}" -o "${TMPDIR}/${PKG}"; then
      sudo pacman -U --needed "${TMPDIR}/${PKG}"
      echo "✓ KinetiDesk ${TAG} installed via pacman!"
    else
      echo "  .pacman asset not found on ${TAG}; falling back to portable tar.gz..."
      install_tarball
    fi
    ;;
  *" fedora "*|*" nobara "*|*" bazzite "*|*" rhel "*|*" centos "*|*" opensuse "*|*" suse "*)
    PKG="KinetiDesk-v${VER}-Linux-x86_64.rpm"
    echo "▸ RPM-based distro detected — installing native .rpm package..."
    if curl -fL --progress-bar "${BASE_URL}/${PKG}" -o "${TMPDIR}/${PKG}"; then
      if command -v dnf >/dev/null 2>&1; then
        sudo dnf install -y "${TMPDIR}/${PKG}"
      elif command -v zypper >/dev/null 2>&1; then
        sudo zypper install -y --allow-unsigned-rpm "${TMPDIR}/${PKG}"
      else
        sudo rpm -Uvh "${TMPDIR}/${PKG}"
      fi
      echo "✓ KinetiDesk ${TAG} installed via RPM!"
    else
      echo "  .rpm asset not found on ${TAG}; falling back to portable tar.gz..."
      install_tarball
    fi
    ;;
  *" debian "*|*" ubuntu "*|*" linuxmint "*|*" pop "*|*" kali "*)
    PKG="KinetiDesk-v${VER}-Linux-amd64.deb"
    echo "▸ Debian/Ubuntu-based distro detected — installing native .deb package..."
    curl -fL --progress-bar "${BASE_URL}/${PKG}" -o "${TMPDIR}/${PKG}"
    sudo apt-get install -y "${TMPDIR}/${PKG}" || sudo dpkg -i "${TMPDIR}/${PKG}"
    echo "✓ KinetiDesk ${TAG} installed via apt/dpkg!"
    ;;
  *)
    echo "▸ Generic/independent distro detected — installing portable archive..."
    install_tarball
    ;;
esac
