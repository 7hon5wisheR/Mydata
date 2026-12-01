#!/bin/bash
__version__="1.0.0.(20) - led"
# =====================================================================================================================================
#      LED
#      Name                       : LED1 CONTROLLER
#      Version                    : 1.0.0.(20) 
#      Date Created               : 12-02-2026
#      Updated                    : 12-02-2026
#      Author                     : Saifuddin
#      Notes                      : install_led.sh - install the LED1 controller service (3 LEDs: RED BCM25, GREEN BCM8, BLUE BCM7).
#                                   Run with the overlay OFF (it writes /etc/systemd/system), then enable the overlay again
#                                   (or run it BEFORE install_all.sh / setup_overlay2.sh). Safe to run again.
#                                   Usage:  sudo ./install_led.sh [--door-open-level 0|1] [--force]
#                                   --force : continue even if SPI0 (BCM8/BCM7 are SPI0 chip-select pins) is enabled.
# ======================================================================================================================================
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BROKER_DIR="$(cd "$HERE/.." && pwd)"
OWNER="${OWNER:-alice}"; DOOR_LEVEL=0; FORCE=0
while [ $# -gt 0 ]; do
  case "$1" in --door-open-level) DOOR_LEVEL="$2"; shift ;; --force) FORCE=1 ;; *) echo "Unknown argument: $1"; exit 1 ;; esac; shift
done
ok(){ echo "  [OK] $*"; }; err(){ echo "  [!!] $*"; }; info(){ echo "  [..] $*"; }
[ "$EUID" -eq 0 ] || { err "Run with sudo"; exit 1; }
[ "$(findmnt -no FSTYPE / 2>/dev/null)" = "overlay" ] && { err "Overlay is ON; the install would be lost at reboot. Disable it first: sudo raspi-config nonint do_overlayfs 1 && sudo reboot"; exit 1; }
[ -f "$HERE/led_controller.py" ] && [ -f "$HERE/led-controller.service" ] || { err "led_controller.py / led-controller.service missing"; exit 1; }
grep -q "cabinet-heartbeat" "$BROKER_DIR/run.py" || { err "run.py has no heartbeat worker (old broker). Use the broker from this package."; exit 1; }

echo "[1] Requirements"
command -v pinctrl >/dev/null || { err "pinctrl not found (Raspberry Pi OS utility)"; exit 1; }
python3 -c 'import systemd.daemon' 2>/dev/null || apt-get install -y python3-systemd
python3 -c 'import systemd.daemon' 2>/dev/null || { err "python3-systemd not available"; exit 1; }
for p in 23 17 24; do pinctrl get $p | grep -Eq '\|\s*(hi|lo)\b' || { err "pinctrl get $p gave no hi/lo level"; exit 1; }; done
ok "pinctrl reads BCM23 / 17 / 24"
CFG=/boot/firmware/config.txt; [ -f "$CFG" ] || CFG=/boot/config.txt
if grep -Eq '^[[:space:]]*dtparam=spi=on|^[[:space:]]*dtoverlay=spi0' "$CFG" 2>/dev/null && [ "$FORCE" != "1" ]; then
  err "SPI0 is enabled in $CFG: BCM8/BCM7 are its chip-select pins and would conflict with LED1 green/blue. Disable SPI0 or use --force."; exit 1; fi
ok "SPI0 not enabled"
pinctrl get 25,8,7 2>/dev/null | sed 's/^/     /'

echo "[2] Installing the service"
sed "s#@BROKER_DIR@#$BROKER_DIR#g; s#@OWNER@#$OWNER#g; s#^Environment=LED_DOOR_OPEN_LEVEL=.*#Environment=LED_DOOR_OPEN_LEVEL=$DOOR_LEVEL#" "$HERE/led-controller.service" > /etc/systemd/system/led-controller.service
chmod 644 /etc/systemd/system/led-controller.service; chmod +x "$HERE/led_controller.py" "$HERE"/*.sh
systemctl daemon-reload; systemctl enable --now led-controller.service
sleep 2
systemctl is-active --quiet led-controller.service && ok "led-controller.service is active" || { err "service not active: journalctl -u led-controller -n 30"; exit 1; }
python3 "$HERE/led_controller.py" --status 2>/dev/null | sed 's/^/     /'
echo; echo "Next: bench test (stop the service first):  sudo systemctl stop led-controller && sudo python3 $HERE/led_controller.py --test ; sudo systemctl start led-controller"
echo "      then verify: sudo $HERE/check_led.sh"
