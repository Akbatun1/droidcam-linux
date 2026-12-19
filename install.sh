#!/usr/bin/env bash
# DroidCam Bridge — installer for Linux (Arch, Debian/Ubuntu, Fedora, openSUSE)
#
# Installs:
#   • backend + GUI into ~/.local/bin
#   • desktop entry into ~/.local/share/applications
#   • PipeWire source config (~/.config/pipewire/pipewire.conf.d)
#   • kernel module configs for v4l2loopback + snd-aloop
#   • optional phone tweaks (--phone): keep screen on while charging + battery exemption
#
# Usage:
#   ./install.sh            normal install
#   ./install.sh --phone    also configure a connected phone (USB debugging on)
#   ./install.sh --no-packages   skip dependency installation
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN_DIR="$HOME/.local/bin"
APP_DIR="$HOME/.local/share/applications"
PW_DIR="$HOME/.config/pipewire/pipewire.conf.d"
PHONE=0
NO_PKGS=0

for a in "$@"; do
  case "$a" in
    --phone) PHONE=1 ;;
    --no-packages) NO_PKGS=1 ;;
  esac
done

msg()  { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
ok()   { printf '\033[1;32m  OK\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33m  !!\033[0m %s\n' "$*"; }

SUDO=""
if [ "$(id -u)" -ne 0 ]; then SUDO="sudo"; fi

PKG=""
if command -v pacman >/dev/null 2>&1; then PKG=pacman
elif command -v apt-get >/dev/null 2>&1; then PKG=apt
elif command -v dnf >/dev/null 2>&1; then PKG=dnf
elif command -v zypper >/dev/null 2>&1; then PKG=zypper
fi

install_missing_arch() {
  # Install only packages that are missing; never upgrade installed ones
  # (avoids partial-upgrade breakage on rolling releases).
  local p
  for p in "$@"; do
    pacman -Q "$p" >/dev/null 2>&1 && continue
    $SUDO pacman -S --noconfirm "$p" >/dev/null || warn "could not install: $p"
  done
}

install_packages() {
  if [ "$NO_PKGS" = "1" ]; then
    msg "Skipping package installation (--no-packages)"
  else
    msg "Installing dependencies (${PKG:-unknown package manager}) ..."
    case "$PKG" in
      pacman)
        install_missing_arch python ffmpeg android-tools pipewire pipewire-pulse wireplumber
        if ! modinfo v4l2loopback >/dev/null 2>&1; then
          install_missing_arch v4l2loopback-dkms
        fi
        ;;
      apt)
        $SUDO apt-get update -qq || true
        $SUDO apt-get install -y python3 ffmpeg adb pipewire pipewire-pulse wireplumber \
          v4l2loopback-dkms "linux-headers-$(uname -r)" >/dev/null 2>&1 \
          || warn "apt could not install all dependencies"
        $SUDO apt-get install -y python3-pyside6.qtwidgets >/dev/null 2>&1 || true
        ;;
      dnf)
        $SUDO dnf install -y python3 ffmpeg android-tools pipewire pipewire-utils wireplumber >/dev/null 2>&1 \
          || warn "dnf could not install all dependencies (ffmpeg may require RPM Fusion)"
        ;;
      zypper)
        $SUDO zypper --non-interactive install python3 ffmpeg android-tools pipewire wireplumber >/dev/null 2>&1 \
          || warn "zypper could not install all dependencies"
        ;;
      *)
        warn "Unknown package manager. Install manually: python3, PySide6, ffmpeg, adb, pipewire (pw-cat), v4l2loopback, snd-aloop"
        ;;
    esac
    if ! python3 -c "import PySide6" >/dev/null 2>&1; then
      msg "PySide6 not importable; trying pip ..."
      python3 -m pip install --user PySide6 >/dev/null 2>&1 \
        || python3 -m pip install --user --break-system-packages PySide6 >/dev/null 2>&1 \
        || warn "PySide6 could not be installed automatically (try: pip install PySide6)"
    fi
    ok "dependencies checked"
  fi
}

install_modules() {
  msg "Kernel module configuration ..."
  $SUDO install -Dm644 "$SCRIPT_DIR/data/droidcam-bridge-modules.conf" /etc/modules-load.d/droidcam-bridge.conf
  $SUDO install -Dm644 "$SCRIPT_DIR/data/droidcam-bridge-modprobe.conf" /etc/modprobe.d/droidcam-bridge.conf
  $SUDO modprobe -r v4l2loopback 2>/dev/null || true
  $SUDO modprobe v4l2loopback 2>/dev/null \
    || warn "could not load v4l2loopback (install v4l2loopback-dkms + kernel headers)"
  $SUDO modprobe snd-aloop 2>/dev/null || warn "could not load snd-aloop"
  local v l
  lsmod | grep -q '^v4l2loopback ' && v="v4l2loopback" || v="v4l2loopback MISSING"
  lsmod | grep -q '^snd_aloop ' && l="snd-aloop" || l="snd-aloop MISSING"
  ok "modules: $v, $l"
}

install_files() {
  msg "Installing files ..."
  mkdir -p "$BIN_DIR" "$APP_DIR" "$PW_DIR"
  install -m755 "$SCRIPT_DIR/bin/droidcam-bridge" "$BIN_DIR/droidcam-bridge"
  install -m755 "$SCRIPT_DIR/bin/droidcam-bridge-gui" "$BIN_DIR/droidcam-bridge-gui"
  sed "s|@BIN_DIR@|$BIN_DIR|g" "$SCRIPT_DIR/data/droidcam-bridge.desktop.in" > "$APP_DIR/droidcam-bridge.desktop"
  chmod 644 "$APP_DIR/droidcam-bridge.desktop"
  install -m644 "$SCRIPT_DIR/data/90-droidcam-bridge-mic.conf" "$PW_DIR/90-droidcam-bridge-mic.conf"
  if command -v kbuildsycoca6 >/dev/null 2>&1; then kbuildsycoca6 --noincremental >/dev/null 2>&1 || true; fi
  ok "files installed to $BIN_DIR"
}

install_audio() {
  msg "Audio source (PipeWire / PulseAudio) ..."
  if command -v wpctl >/dev/null 2>&1 && pgrep -x pipewire >/dev/null 2>&1; then
    systemctl --user restart pipewire pipewire-pulse wireplumber 2>/dev/null || true
    local id=""
    for _ in $(seq 1 20); do
      id=$(wpctl status 2>/dev/null | grep "DroidCam Bridge Microphone" | grep -oE '[0-9]+\.' | head -1 | tr -d '.')
      [ -n "$id" ] && break
      sleep 0.5
    done
    if [ -n "$id" ]; then
      wpctl set-default "$id" >/dev/null 2>&1 || true
      sleep 0.8
      # WirePlumber may still be restoring its saved state right after the
      # restart and can override the default; set it once more if needed.
      if ! pactl get-default-source 2>/dev/null | grep -q "droidcam-bridge-mic"; then
        id=$(wpctl status 2>/dev/null | grep "DroidCam Bridge Microphone" | grep -oE '[0-9]+\.' | head -1 | tr -d '.')
        [ -n "$id" ] && wpctl set-default "$id" >/dev/null 2>&1 || true
      fi
      ok "PipeWire source ready (id=$id) and set as default input"
    else
      warn "PipeWire source did not appear yet; log out and back in, then check: wpctl status | grep -i droidcam"
    fi
  elif command -v pactl >/dev/null 2>&1; then
    pactl load-module module-alsa-source device=hw:Loopback,1,0 channels=1 rate=16000 format=s16le \
      source_properties=device.description="DroidCam Bridge Microphone" >/dev/null 2>&1 \
      && ok "PulseAudio source loaded (add the same pactl line to ~/.config/pulse/default.pa for persistence)" \
      || warn "could not load the PulseAudio source"
  else
    warn "No PipeWire/PulseAudio command-line tools found; audio source not configured"
  fi
}

phone_setup() {
  msg "Phone tweaks via adb ..."
  if ! command -v adb >/dev/null 2>&1; then warn "adb not found"; return; fi
  if ! adb devices 2>/dev/null | grep -q $'\tdevice'; then
    warn "No adb device. Connect the phone with USB debugging enabled and re-run: ./install.sh --phone"
    return
  fi
  adb shell settings put global stay_on_while_plugged_in 7 >/dev/null 2>&1 || true
  adb shell settings put system screen_off_timeout 1800000 >/dev/null 2>&1 || true
  adb shell dumpsys deviceidle whitelist +com.dev47apps.obsdroidcam >/dev/null 2>&1 || true
  ok "keep screen on while charging + battery optimisation exemption applied"
}

install_packages
install_modules
install_files
install_audio
if [ "$PHONE" = "1" ]; then phone_setup; fi

echo
msg "Done."
echo "Usage:"
echo "  • Launch 'DroidCam Bridge' from your application menu (or run: droidcam-bridge-gui)"
echo "  • Open the DroidCam app on the phone and keep the screen on."
echo "  • GUI: WiFi (IP/Port) or USB (adb), pick Camera/Microphone → Start → Test…"
echo "  • Discord/OBS/Zoom: camera = 'DroidCam Bridge', microphone = 'DroidCam Bridge Microphone'"
