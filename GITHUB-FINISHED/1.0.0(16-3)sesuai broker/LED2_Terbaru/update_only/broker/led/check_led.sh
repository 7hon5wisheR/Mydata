#!/bin/bash
__version__="1.0.0.(23) - led"
# =====================================================================================================================================
#      LED
#      Name                       : LED1 CHECK
#      Version                    : 1.0.0.(23) 
#      Date Created               : 12-02-2026
#      Updated                    : 12-04-2026
#      Author                     : Saifuddin
#      Notes                      : check_led.sh - LED1 status (service, files, heartbeat, inputs, outputs). Usage: sudo ./check_led.sh
# ======================================================================================================================================
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"; F=0
ok(){ echo "[ OK ] $*"; }; bad(){ echo "[FAIL] $*"; F=$((F+1)); }
lvl(){ pinctrl get "$1" | grep -o '| *[a-z]*' | head -1 | tr -d '| '; }
systemctl is-enabled led-controller.service >/dev/null 2>&1 && ok "led-controller enabled" || bad "led-controller not enabled"
systemctl is-active led-controller.service >/dev/null 2>&1 && ok "led-controller active" || bad "led-controller not active"
cmp -s "$HERE/led_controller.py" /opt/cabinet/led_controller.py && ok "/opt/cabinet/led_controller.py matches the package" || bad "/opt/cabinet/led_controller.py missing or different"
if [ -e /run/cabinet-heartbeat ]; then age=$(( $(date +%s) - $(stat -c %Y /run/cabinet-heartbeat) )); [ "$age" -le 5 ] && ok "heartbeat fresh (${age}s)" || bad "heartbeat stale (${age}s) - is run.py running? (sudo systemctl restart send)"; else bad "no /run/cabinet-heartbeat"; fi
for p in 23 17 24; do v=$(lvl $p); [ "$v" = hi ] || [ "$v" = lo ] && ok "BCM$p = $v" || bad "BCM$p unreadable"; done
echo "outputs: R(BCM25)=$(lvl 25)  G(BCM8)=$(lvl 8)  B(BCM7)=$(lvl 7)   (hi = LED channel on)"
journalctl -u led-controller -n 5 --no-pager 2>/dev/null | sed 's/^/   /'
echo; [ $F -eq 0 ] && echo "RESULT: ALL OK" || echo "RESULT: $F FAIL"; exit $F
