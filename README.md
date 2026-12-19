# DroidCam Bridge

Use your **Android phone as a webcam and microphone on Linux** — with a clean
Qt GUI, a virtual V4L2 camera, and a PipeWire/PulseAudio microphone source.

DroidCam Bridge talks to the current DroidCam Android app (10.x) over its
modern HTTP protocol. Unlike the legacy Linux client, it supports **both
video and audio**, works over **WiFi or USB (adb)**, and needs no OBS Studio.

```
┌──────────────┐   WiFi / USB(adb)   ┌──────────────────┐   v4l2loopback   ┌───────────────┐
│ DroidCam app │ ──────────────────▶ │ droidcam-bridge  │ ───────────────▶ │ /dev/video3   │
│  (10.x)      │   JPEG video (v5)   │    (backend)     │                  │ "DroidCam     │
│              │   AAC audio  (v2)   │                  │   ALSA loopback  │  Bridge"      │
└──────────────┘                     └──────────────────┘ ───────────────▶ │ DroidCam      │
                                                                           │ Bridge        │
                                                                           │ Microphone    │
                                                                           └───────────────┘
```

## Features

- **Camera + microphone**, camera only, or microphone only
- **WiFi** (editable IP and port) or **USB** via adb port forwarding
- **Resolution**: 640×480, 1280×720, 1920×1080 (what the phone/app allows)
- **Rotation**: 0°, 90°, 180°, 270° — fixed in the virtual camera output
- **Test window**: live camera preview, microphone level meter (dB) and
  “play on speakers” monitoring
- **Optional jitter buffer**: `DROIDCAM_PREBUFFER_FRAMES` (e.g. `12` ≈ 280 ms)
  absorbs the bursty AAC delivery of the app at the cost of extra latency;
  default is `0` (no pre-buffer, lowest latency)
- Auto-reconnect, single-instance guard, clean shutdown of child processes
- Works on **PipeWire** desktops (KDE Plasma, GNOME, …) and falls back to
  PulseAudio for the microphone source

## Requirements

- Linux with Python 3.9+ and **PySide6**
- `ffmpeg`
- `adb` (Android platform tools) — only for USB connections
- `v4l2loopback` kernel module (virtual camera) and `snd-aloop` (ALSA loopback)
- PipeWire (`pw-cat`, `wpctl`) or PulseAudio (`pactl`) for the microphone source
- **DroidCam** app on the phone (Play Store: *DroidCam Webcam & OBS Camera*,
  package `com.dev47apps.obsdroidcam`), version 10.x

## Install

```bash
git clone https://github.com/<you>/droidcam-linux.git
cd droidcam-bridge
./install.sh
```

`install.sh` detects Arch (`pacman`), Debian/Ubuntu (`apt`), Fedora (`dnf`) and
openSUSE (`zypper`), installs the missing dependencies, copies the files to
`~/.local/bin`, adds the desktop entry, writes the kernel-module configuration
(`/etc/modules-load.d`, `/etc/modprobe.d`) and sets up the PipeWire source.
On Arch-based systems it only installs packages that are missing — it never
upgrades installed packages.

Options:

```bash
./install.sh --phone        # also tweak a USB-connected phone via adb:
                            # keep screen on while charging + battery exemption
./install.sh --no-packages  # skip dependency installation
```

After installation launch **DroidCam Bridge** from the application menu
(or run `droidcam-bridge-gui`).

> On first start make sure the `v4l2loopback` and `snd-aloop` modules are
> loaded (the installer does this, and they are configured to load at boot).
> If the microphone source is missing after install, log out and back in once.

## Usage

1. Open the **DroidCam** app on the phone (keep the screen on; while charging
   the installer’s `--phone` step keeps it awake).
2. Start **DroidCam Bridge** on the PC.
3. Choose **Connection**:
   - **WiFi**: enter the IP and port shown in the DroidCam app (default port 4747)
   - **USB (adb)**: enable *Developer options → USB debugging* on the phone,
     plug in a data cable and accept the debugging prompt
4. Choose what to share: **Camera (webcam)**, **Microphone**, or both; pick a
   resolution and rotation if needed.
5. Press **Start** — the status line shows `Connected: camera ✓ | microphone ✓`.
6. Press **Test…** to preview the camera and check the microphone level. Tick
   “Play sound on speakers” to hear the phone microphone.
7. In your app (Discord, Zoom, OBS, browser, …) select:
   - Camera: **DroidCam Bridge** (the virtual V4L2 device, usually `/dev/video3`)
   - Microphone: **DroidCam Bridge Microphone**

### Notes

- Changing **Rotation** while the bridge is running restarts the stream
  automatically with the new orientation.
- The free DroidCam app limits HD video: 640×480 is watermark-free, 1280×720
  has a watermark, 1920×1080 requires the Pro upgrade.
- In OBS you only need the video device (or pick both); in Discord/Zoom select
  camera and microphone separately.
- The phone must remain in the DroidCam app with the screen on while streaming.

## CLI (backend)

The GUI starts the backend for you, but it can also be used directly:

```bash
droidcam-bridge --wifi 192.168.1.50 --port 4747        # camera + microphone
droidcam-bridge --usb --port 4747                      # USB (adb port forward)
droidcam-bridge --wifi 192.168.1.50 --video-only       # camera only
droidcam-bridge --wifi 192.168.1.50 --audio-only       # microphone only
droidcam-bridge --wifi 192.168.1.50 --res 640x480 --rotate 90
```

| Option | Meaning |
|---|---|
| `--wifi [IP]` | force WiFi (default IP `192.168.1.100`) |
| `--usb` | force USB via adb port forwarding |
| `--port N` | DroidCam port (default 4747) |
| `--res WxH` / `--640` / `--720` / `--1080` | video resolution (default 1280×720) |
| `--rotate 0\|90\|180\|270` | rotate the camera image |
| `--video-only` / `--audio-only` | disable microphone / camera |
| *(no mode option)* | automatic: USB if an adb device is present, else WiFi |

Stop with `Ctrl+C`; the backend kills its ffmpeg children and releases the
loopback device.

## Troubleshooting

- **No sound**: make sure the `snd-aloop` module is loaded (`lsmod | grep
  snd_aloop`) and the source exists: `wpctl status | grep -i "DroidCam
  Bridge"` (or `pactl list short sources | grep droidcam`). The source is set
  as the default input by the installer. The backend log must show
  `audio stream started -> hw:Loopback,0,0 ...`.
- **Audio is choppy**: run with `DROIDCAM_PREBUFFER_FRAMES=12` (environment
  variable) to add a ~280 ms jitter buffer. On weak WiFi, prefer USB (adb) or
  lower the video resolution (video shares the same link).
- **Camera not listed in apps**: start the bridge first, then open/refresh the
  application; the virtual device only exposes capture capabilities while a
  stream is running.
- **`v4l2loopback` missing**: install `v4l2loopback-dkms` plus kernel headers
  matching your kernel (`linux-headers` on Arch, `linux-headers-$(uname -r)`
  on Debian/Ubuntu). Some kernel packages ship the module built-in.
- **USB device not found**: check cable (data cable, not charge-only), enable
  USB debugging, accept the RSA prompt (`adb devices` must list the phone).
- **App updates**: the protocol matches DroidCam 10.x. A future app update
  could change it; please open an issue with the app version.

## How it works

- Video: `GET /v5/video/jpg/<w>x<h>/port/0/os/<distro>/.../nonce/5912/` on
  TCP port 4747 returns 12-byte framed JPEG images (big-endian `u64 pts` +
  `u32 length`), which are piped to ffmpeg → `v4l2loopback`.
- Audio: a second connection with `GET /v2/audio` (only while video is
  active) returns an AAC `AudioSpecificConfig` packet followed by raw AAC
  frames; the backend wraps them in ADTS and pipes them through ffmpeg to
  `hw:Loopback,0,0` (16 kHz mono S16LE). A PipeWire adapter exposes
  `hw:Loopback,1,0` as **DroidCam Bridge Microphone**.
- See [docs/PROTOCOL.md](docs/PROTOCOL.md) for protocol details.

## Browser test page

`tools/webcam-test.html` is a standalone page to test the virtual camera and
microphone from any browser (permission prompt, live preview, resolution/FPS,
microphone level in dBFS, speaker monitoring, snapshot):

```bash
python3 -m http.server --bind 127.0.0.1 --directory tools 8765
# open http://127.0.0.1:8765/webcam-test.html
```

In the device lists pick **DroidCam Bridge** and **DroidCam Bridge Microphone**
(labels appear after granting permission). Browsers only allow media access in
a secure context (`http://localhost` or HTTPS).

## Project layout

```
droidcam-linux/
├── bin/droidcam-bridge        backend (Python 3, no GUI deps)
├── bin/droidcam-bridge-gui    PySide6 GUI
├── data/                      module configs, PipeWire drop-in, desktop entry
├── docs/PROTOCOL.md           protocol notes
├── tools/webcam-test.html     standalone browser test page
├── install.sh                 multi-distro installer
└── uninstall.sh
```

## License

MIT — see [LICENSE](LICENSE).
