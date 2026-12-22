#!/usr/bin/env bash
set -u

FAILS=0
pass() { printf "[OK]   %s\n" "$1"; }
fail() { printf "[FAIL] %s\n" "$1"; FAILS=$((FAILS + 1)); }

echo "=== 1. Python modules ==="
python3 - <<'PY'
mods = [
    ("picamera2", "picamera2"),
    ("flask", "flask"),
    ("waitress", "waitress"),
    ("opencv", "cv2"),
    ("numpy", "numpy"),
    ("pillow", "PIL"),
    ("img2pdf", "img2pdf"),
    ("requests", "requests"),
]
missing = []
for label, mod in mods:
    try:
        __import__(mod)
        print(f"[OK]   python:{label}")
    except Exception as e:
        print(f"[FAIL] python:{label} -> {e}")
        missing.append(label)
raise SystemExit(1 if missing else 0)
PY
[ $? -eq 0 ] || FAILS=$((FAILS + 1))

echo "=== 2. System and network tools ==="
for cmd in ffmpeg i2cdetect nc nmcli git curl wget; do
  command -v "$cmd" >/dev/null 2>&1 && pass "cmd:$cmd" || fail "cmd:$cmd"
done

echo "=== 3. Camera tools and boot config ==="
if command -v rpicam-hello >/dev/null 2>&1; then
  pass "cmd:rpicam-hello"
elif command -v libcamera-hello >/dev/null 2>&1; then
  pass "cmd:libcamera-hello"
else
  fail "camera-cli (rpicam-hello / libcamera-hello)"
fi

CFG="/boot/firmware/config.txt"
[ -f "$CFG" ] || CFG="/boot/config.txt"
grep -q '^camera_auto_detect=0' "$CFG" && pass "config:camera_auto_detect=0" || fail "config:camera_auto_detect=0"
grep -q '^dtoverlay=arducam-64mp' "$CFG" && pass "config:dtoverlay=arducam-64mp" || fail "config:dtoverlay=arducam-64mp"

echo "=== 4. Battery and Tailscale services ==="
systemctl is-active --quiet pisugar-server && pass "service:pisugar-server" || fail "service:pisugar-server"
systemctl is-active --quiet tailscaled && pass "service:tailscaled" || fail "service:tailscaled"
tailscale status >/dev/null 2>&1 && pass "tailscale:auth" || fail "tailscale:auth"

echo "=== 5. I2C bus check ==="
if [ -e /dev/i2c-1 ]; then
  i2cdetect -y 1 2>/dev/null | grep -E -q '(32|75|3[0-9]|7[0-9])' && pass "i2c:devices-detected" || fail "i2c:no-expected-addr"
else
  fail "i2c:/dev/i2c-1-missing"
fi

echo "=== Summary ==="
if [ "$FAILS" -eq 0 ]; then
  echo "ALL PASSED"
  exit 0
else
  echo "FAILED CHECKS: $FAILS"
  exit 1
fi