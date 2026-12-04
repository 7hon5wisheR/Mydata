#!/bin/bash
__version__="1.0.0.(22) - led"
# =====================================================================================================================================
#      LED
#      Name                       : LED1 INSTALL
#      Version                    : 1.0.0.(22) 
#      Date Created               : 12-02-2026
#      Updated                    : 12-02-2026
#      Author                     : Saifuddin
#      Notes                      : install_led.sh - runs the installation steps of the LED1 Controller Guide (section 8) and adds the pre-create of
#                                   /run/cabinet-heartbeat for the application user (the guide allows it). Run with the overlay OFF.
#                                   Usage:  sudo ./install_led.sh [--force]     (--force: continue even if SPI0 is enabled)
# ======================================================================================================================================
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BROKER_DIR="$(cd "$HERE/.." && pwd)"
FORCE=0; [ "${1:-}" = "--force" ] && FORCE=1
ok(){ echo "  [OK] $*"; }; err(){ echo "  [!!] $*"; }
[ "$EUID" -eq 0 ] || { err "Run with sudo"; exit 1; }
[ "$(findmnt -no FSTYPE / 2>/dev/null)" = "overlay" ] && { err "Overlay is ON; the install would be lost at reboot. Disable it first: sudo raspi-config nonint do_overlayfs 1 && sudo reboot"; exit 1; }
sed -i 's/\r$//' "$HERE/led_controller.py" "$HERE/led-controller.service"
[ -f "$HERE/led_controller.py" ] && [ -f "$HERE/led-controller.service" ] || { err "led_controller.py / led-controller.service missing"; exit 1; }
grep -q "cabinet-heartbeat" "$BROKER_DIR/run.py" || { err "run.py has no heartbeat (old broker). Use run.py from this package."; exit 1; }

echo "[1] sudo apt install python3-systemd"
python3 -c 'import systemd.daemon' 2>/dev/null || apt-get install -y python3-systemd
python3 -c 'import systemd.daemon' 2>/dev/null || { err "python3-systemd not available"; exit 1; }
ok "python3-systemd"

echo "[2] command -v pinctrl ; pinctrl get 23"
command -v pinctrl >/dev/null || { err "pinctrl not found"; exit 1; }
pinctrl get 23 | grep -Eq '\|\s*(hi|lo)\b' || { err "pinctrl get 23 does not print hi or lo"; exit 1; }
ok "pinctrl get 23 -> $(pinctrl get 23)"

echo "[3] SPI0 (BCM8 and BCM7 are SPI0 chip-select pins)"
CFG=/boot/firmware/config.txt; [ -f "$CFG" ] || CFG=/boot/config.txt
if grep -Eq '^[[:space:]]*dtparam=spi=on|^[[:space:]]*dtoverlay=spi0' "$CFG" 2>/dev/null && [ "$FORCE" != "1" ]; then
  err "SPI0 is enabled in $CFG. Disable it: sudo raspi-config nonint do_spi 1 ; sudo reboot  (or use --force)"; exit 1; fi
ok "SPI0 not enabled"

echo "[4] Install files (guide section 8)"
mkdir -p /opt/cabinet
install -m 644 "$HERE/led_controller.py" /opt/cabinet/
install -m 644 "$HERE/led-controller.service" /etc/systemd/system/
OWNER="$(systemctl show -p User --value send.service 2>/dev/null)"; OWNER="${OWNER:-alice}"; id "$OWNER" >/dev/null 2>&1 || OWNER=alice
echo "f /run/cabinet-heartbeat 0664 $OWNER $OWNER -" > /etc/tmpfiles.d/cabinet-heartbeat.conf
systemd-tmpfiles --create /etc/tmpfiles.d/cabinet-heartbeat.conf
ok "/opt/cabinet/led_controller.py, led-controller.service, /run/cabinet-heartbeat (owner $OWNER)"
systemctl daemon-reload
systemctl enable --now led-controller.service
sleep 2
systemctl status led-controller.service --no-pager | head -5
systemctl is-active --quiet led-controller.service && ok "led-controller.service active" || { err "not active: journalctl -u led-controller -n 30"; exit 1; }
echo; echo "Next: sudo systemctl restart send   (so run.py starts the heartbeat), then: sudo $HERE/check_led.sh"
