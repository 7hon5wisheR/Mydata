#!/bin/bash
__version__="1.0.0.(20) - led"
# =====================================================================================================================================
#      LED
#      Name                       : LED1 CONTROLLER
#      Version                    : 1.0.0.(20) 
#      Date Created               : 12-02-2026
#      Updated                    : 12-02-2026
#      Author                     : Saifuddin
#      Notes                      : check_led.sh - LED1 status (service, heartbeat, inputs, color). Usage: sudo ./check_led.sh
# ======================================================================================================================================
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; F=0
ok(){ echo "[ OK ] $*"; }; bad(){ echo "[FAIL] $*"; F=$((F+1)); }
systemctl is-enabled led-controller.service >/dev/null 2>&1 && ok "led-controller enabled" || bad "led-controller not enabled"
systemctl is-active led-controller.service >/dev/null 2>&1 && ok "led-controller active" || bad "led-controller not active"
systemctl is-active send.service >/dev/null 2>&1 && ok "send.service active (main application)" || bad "send.service not active (LED shows RED when idle)"
if [ -e /run/cabinet-heartbeat ]; then age=$(( $(date +%s) - $(stat -c %Y /run/cabinet-heartbeat) )); [ "$age" -le 5 ] && ok "heartbeat fresh (${age}s)" || bad "heartbeat stale (${age}s)"; else bad "no /run/cabinet-heartbeat"; fi
python3 "$HERE/led_controller.py" --status 2>/dev/null || bad "could not read the pins (pinctrl)"
echo "LED outputs now: R(BCM25)=$(pinctrl get 25 | grep -o '| *[a-z]*' | head -1)  G(BCM8)=$(pinctrl get 8 | grep -o '| *[a-z]*' | head -1)  B(BCM7)=$(pinctrl get 7 | grep -o '| *[a-z]*' | head -1)"
journalctl -u led-controller -n 5 --no-pager 2>/dev/null | sed 's/^/   /'
echo; [ $F -eq 0 ] && echo "RESULT: ALL OK" || echo "RESULT: $F FAIL"; exit $F
