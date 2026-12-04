#!/bin/bash
__version__="1.0.0.(22) - led"
# =====================================================================================================================================
#      LED
#      Name                       : LED1 REMOVE
#      Version                    : 1.0.0.(22) 
#      Date Created               : 12-02-2026
#      Updated                    : 12-02-2026
#      Author                     : Saifuddin
#      Notes                      : remove_led.sh - uninstall the LED1 service and switch the LEDs off. Overlay must be OFF.
# ======================================================================================================================================
[ "$EUID" -eq 0 ] || { echo "Run with sudo"; exit 1; }
[ "$(findmnt -no FSTYPE / 2>/dev/null)" = "overlay" ] && { echo "Overlay is ON. Disable it first."; exit 1; }
systemctl disable --now led-controller.service 2>/dev/null
rm -f /etc/systemd/system/led-controller.service /etc/tmpfiles.d/cabinet-heartbeat.conf /run/cabinet-heartbeat; rm -rf /opt/cabinet
systemctl daemon-reload
for p in 25 8 7; do pinctrl set $p op dl 2>/dev/null; done
echo "Removed. LED outputs BCM25/8/7 are driven low (LEDs off)."
