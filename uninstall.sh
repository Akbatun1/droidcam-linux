#!/usr/bin/env bash
# DroidCam Bridge — uninstaller
set -u

BIN_DIR="$HOME/.local/bin"
APP_DIR="$HOME/.local/share/applications"
PW_DIR="$HOME/.config/pipewire/pipewire.conf.d"
SUDO=""
[ "$(id -u)" -ne 0 ] && SUDO="sudo"

rm -f "$BIN_DIR/droidcam-bridge" "$BIN_DIR/droidcam-bridge-gui"
rm -f "$APP_DIR/droidcam-bridge.desktop"
rm -f "$PW_DIR/90-droidcam-bridge-mic.conf"
$SUDO rm -f /etc/modules-load.d/droidcam-bridge.conf /etc/modprobe.d/droidcam-bridge.conf
if command -v kbuildsycoca6 >/dev/null 2>&1; then kbuildsycoca6 --noincremental >/dev/null 2>&1 || true; fi
echo "DroidCam Bridge files removed."
echo "Optional cleanup:"
echo "  sudo modprobe -r v4l2loopback snd-aloop"
echo "  systemctl --user restart pipewire wireplumber"
