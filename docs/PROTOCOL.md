# DroidCam 10.x protocol notes

These notes describe the subset of the DroidCam Android app protocol (package
`com.dev47apps.obsdroidcam`, version 10.0) that DroidCam Bridge uses. They were
derived from the official OBS plugin sources and by observing the app's network
responses.

## Transport

- TCP port **4747** (default; configurable in the app)
- Over USB the client forwards the port with `adb forward tcp:4747 tcp:4747`
  and connects to `127.0.0.1:4747`.
- Requests are plain ASCII lines **without** CRLF/HTTP version, e.g.
  `GET /v2/audio`.

## Video

```
GET /v5/video/jpg/<width>x<height>/port/<usb_port>/os/<os-id>/obs/<obs-ver>/client/<client-ver>/hdr/<0|1>/nonce/5912/
```

- Formats: `jpg`, `avc`, `hevc` (this project uses `jpg`/MJPEG).
- `client-ver` must be ≥ 100. For client versions ≥ 100 the app validates the
  `nonce` field; `5912` is the value the official OBS plugin sends.
- If the request is rejected (wrong nonce, unsupported format, …) the app
  answers with a 12-byte frame header filled with `0xFF` and closes the socket.
- Response: a stream of frames, each prefixed with a 12-byte big-endian header:

  | bytes | type | meaning |
  |---|---|---|
  | 0–7 | `u64` | presentation timestamp (`0xFFFFFFFFFFFFFFFF` = config packet) |
  | 8–11 | `u32` | payload length |

  An MJPEG payload starts with `FF D8` and ends with `FF D9`.

- The legacy `CMD /v3/video/<fmt>/<w>x<h>` command still works for video, but
  the app no longer supports legacy audio.

## Audio

- Open a **second** TCP connection **after** the video stream is running and
  send `GET /v2/audio`.
- The app only serves audio while its streaming state is active (`state == 2`,
  set when a video stream starts). If audio is requested too early the app
  retries internally for ~1.2 s and then closes the connection; the backend
  simply reconnects.
- Response frames use the same 12-byte header:
  1. a **config packet** (`pts = 0xFFFFFFFFFFFFFFFF`) whose payload is the AAC
     `AudioSpecificConfig` (typically `12 08`: AAC-LC, 44.1 kHz, mono);
  2. raw **AAC frames** (no ADTS header), typically 300–400 bytes each.
- The backend prepends a 7-byte ADTS header (built from the
  `AudioSpecificConfig`) to each frame before feeding ffmpeg.
- The app sends frames in small bursts (median inter-arrival ~23 ms, p95
  ~46 ms, max ~70–90 ms). Without buffering the ALSA loopback can underrun and
  the audio sounds choppy; the backend optionally collects N frames before
  starting ffmpeg (`DROIDCAM_PREBUFFER_FRAMES`, e.g. 12 ≈ 280 ms, default 0).
- Legacy `CMD /v2/audio` (and the old UDP port 4748 / Speex stream) is
  answered with `legacy audio is not supported` / HTTP 404.

## Endpoints used by the app UI (not required here)

- `GET /v1/phone/name`, `GET /v1/phone/battery_info`, `GET /v1/camera/camera_list`
- `PUT /v1/camera/...` remote controls (`/v1/camera/info` returns
  `550 Restricted` on the free app)
- `GET /ping`, `GET /battery HTTP/1.1` (OBS plugin helpers)
