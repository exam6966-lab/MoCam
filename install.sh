#!/usr/bin/env bash
# تثبيت حزمة MoCam على Raspberry Pi Zero 2 W
# التشغيل: bash ~/mocam/install.sh (بدون sudo)
set -euo pipefail

[ "$EUID" -ne 0 ] || { echo "شغّل السكريبت بدون sudo"; exit 1; }

REPO_DIR="$HOME/mocam"
SSH_KEY="$HOME/.ssh/mocam_key"

echo "== [0/5] فحص مستودع GitHub =="
if [ -d "$REPO_DIR/.git" ]; then
  if [ -f "$SSH_KEY" ]; then
    export GIT_SSH_COMMAND="ssh -i $SSH_KEY -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new"
  fi
  git -C "$REPO_DIR" fetch --all --prune || true
  git -C "$REPO_DIR" pull --ff-only || echo "تحذير: تعذر التحديث التلقائي، سنستمر بالنسخة المحلية"
fi

echo "== [1/5] مكتبات النظام و Python (apt) =="
sudo apt-get update
sudo apt-get install -y \
  python3-picamera2 ffmpeg python3-flask python3-waitress \
  python3-opencv python3-numpy python3-pil python3-img2pdf python3-requests \
  network-manager i2c-tools netcat-openbsd git curl wget ca-certificates

echo "== [2/5] حزم كاميرا Arducam و config.txt =="
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT
wget -qO "$TMP_DIR/install_pivariety_pkgs.sh" \
  https://github.com/ArduCAM/Arducam-Pivariety-V4L2-Driver/releases/download/install_script/install_pivariety_pkgs.sh
chmod +x "$TMP_DIR/install_pivariety_pkgs.sh"
"$TMP_DIR/install_pivariety_pkgs.sh" -p libcamera_dev
"$TMP_DIR/install_pivariety_pkgs.sh" -p libcamera_apps

CFG="/boot/firmware/config.txt"
[ -f "$CFG" ] || CFG="/boot/config.txt"
sudo cp -n "$CFG" "${CFG}.bak" || true

if grep -q '^camera_auto_detect=' "$CFG"; then
  sudo sed -i 's/^camera_auto_detect=.*/camera_auto_detect=0/' "$CFG"
else
  printf '\n[all]\ncamera_auto_detect=0\n' | sudo tee -a "$CFG" >/dev/null
fi
grep -q '^dtoverlay=arducam-64mp' "$CFG" || printf 'dtoverlay=arducam-64mp\n' | sudo tee -a "$CFG" >/dev/null

echo "== [3/5] وحدة الطاقة PiSugar 2 =="
sudo raspi-config nonint do_i2c 0
wget -qO "$TMP_DIR/pisugar-power-manager.sh" https://cdn.pisugar.com/release/pisugar-power-manager.sh
echo "اتبع موجه PiSugar واختر PiSugar 2 (2-LEDs) ثم أدخل بياناتك إذا طُلبت"
bash "$TMP_DIR/pisugar-power-manager.sh" -c release || true
sudo systemctl enable pisugar-server 2>/dev/null || true
sudo systemctl restart pisugar-server 2>/dev/null || true

echo "== [4/5] تثبيت وربط Tailscale =="
if ! command -v tailscale >/dev/null 2>&1; then
  curl -fsSL https://tailscale.com/install.sh | sh
fi
sudo systemctl enable --now tailscaled
echo "لتسجيل الدخول إذا لم يكن الجهاز مرتبطًا: sudo tailscale up"

echo "== [5/5] الفحص النهائي =="
check() {
  if eval "$2" >/dev/null 2>&1; then
    echo "OK   $1"
  else
    echo "FAIL $1"
  fi
}

check "Python libs" "python3 -c 'import picamera2, flask, waitress, cv2, numpy, PIL, img2pdf, requests'"
check "ffmpeg" "ffmpeg -version"
check "i2cdetect" "command -v i2cdetect"
check "pisugar-server" "systemctl is-active pisugar-server"
check "tailscaled" "systemctl is-active tailscaled"
check "tailscale auth" "tailscale status"
check "camera tools" "command -v rpicam-hello || command -v libcamera-hello"

echo "انتهى التثبيت. يُفضّل تنفيذ: sudo reboot ثم فحص الكاميرا."