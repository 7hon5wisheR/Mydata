#!/usr/bin/env python3
__version__ = "1.0.0.(23) - led"
# =====================================================================================================================================
#      LED
#      Name                       : LED1 CONTROLLER
#      Version                    : 1.0.0.(23) 
#      Date Created               : 12-02-2026
#      Updated                    : 12-04-2026
#      Author                     : Saifuddin
#      Notes                      : LED1 service - the Python program of the "LED1 Controller Guide" (December 2026), section 6, with TWO lines added in main()
#                                   to match this broker's pin levels (marked "# BROKER:"). Everything else is the guide's code, unchanged.
#                                   RGB = BCM25 red, BCM8 green, BCM7 blue (active HIGH). Observed (broker levels): BCM23 scan = LOW while scanning,
#                                   BCM17 door = HIGH when open, BCM24 unlock = HIGH when unlocked.
#                                   Heartbeat file /run/cabinet-heartbeat is touched by the run.py main loop about once per second.
# ======================================================================================================================================
"""LED1 service for Raspberry Pi with the pinctrl utility installed."""
import os
import re
import time
import subprocess
from pathlib import Path
from systemd import daemon

RGB = (25, 8, 7)
INPUTS = (23, 17, 24)
COLORS = {'WHITE': (1,1,1), 'GREEN': (0,1,0),
          'YELLOW': (1,1,0), 'BLUE': (0,0,1),
          'RED': (1,0,0)}
HEARTBEAT = Path('/run/cabinet-heartbeat')
MAIN_UNIT = os.getenv('CABINET_UNIT', '')


def pinctrl(*args):
    return subprocess.check_output(
        ['pinctrl', *map(str, args)], text=True, timeout=0.5)


def read_pin(pin):
    # Read pad level without requesting or reconfiguring the line.
    text = pinctrl('get', pin)
    match = re.search(r'\|\s*(hi|lo)\b', text)
    if not match:
        raise RuntimeError(f'Unexpected GPIO {pin}: {text}')
    return match.group(1) == 'hi'


def healthy():
    if MAIN_UNIT:
         result = subprocess.run(
             ['systemctl', 'is-active', '--quiet', MAIN_UNIT],
             timeout=0.5)
         if result.returncode != 0:
             return False
    try:
         age = time.time() - HEARTBEAT.stat().st_mtime
         return 0 <= age <= 5
    except FileNotFoundError:
         # Optional process-only mode; cannot detect freezes.
         return bool(MAIN_UNIT) and not REQUIRE_HEARTBEAT


REQUIRE_HEARTBEAT = os.getenv('REQUIRE_HEARTBEAT', '1') == '1'


def choose_color(scan, door, unlock, ok):
    if scan:
        return 'BLUE'
    if not door:
        return 'YELLOW'
    if unlock:
        return 'GREEN'
    return 'WHITE' if ok else 'RED'


def show(color):
    for pin, level in zip(RGB, COLORS[color]):
        pinctrl('set', pin, 'op', 'dh' if level else 'dl')


def main():
    current = None
    changed = float('-inf')
    daemon.notify('READY=1')
    while True:
        scan, door, unlock = (read_pin(p) for p in INPUTS)
        scan = not scan   # BROKER: GPIO23 is the reader SHUTDOWN pin: LOW = reader enabled (scanning), HIGH = idle
        door = not door   # BROKER: GPIO17 HIGH = door open (door.py); choose_color() expects door = 1 when CLOSED
        target = choose_color(scan, door, unlock, healthy())
        now = time.monotonic()
        if target != current and now - changed >= 0.5:
            show(target)
            current = target
            changed = time.monotonic()
        daemon.notify('WATCHDOG=1')
        time.sleep(0.05)


if __name__ == '__main__':
    main()
