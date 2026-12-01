#!/usr/bin/env python3
__version__ = "1.0.0.(20) - led"
# =====================================================================================================================================
#      LED
#      Name                       : LED1 CONTROLLER
#      Version                    : 1.0.0.(20) 
#      Date Created               : 12-02-2026
#      Updated                    : 12-02-2026
#      Author                     : Saifuddin
#      Notes                      : Independent cabinet indicator (LED1). Based on "LED1 Controller Guide" (December 2026).
#                                   Three LED outputs, each with its own GPIO: RED=BCM25, GREEN=BCM8, BLUE=BCM7 (active HIGH).
#                                   Observes (never claims or reconfigures) three existing signals with `pinctrl get`:
#                                     BCM23 = scanning (reader.py SHUTDOWN_GPIO, HIGH while the reader is on)
#                                     BCM17 = door (per the LED1 guide: LOW = open)         <- polarity set by LED_DOOR_OPEN_LEVEL
#                                     BCM24 = unlock (library/lock1.py: HIGH = unlocked)
#                                   Priority: 1 scanning BLUE | 2 door open YELLOW | 3 unlocked GREEN | 4 locked+healthy WHITE | 5 locked+failed RED
#                                   Health = heartbeat file /run/cabinet-heartbeat (touched by run.py every second) and, if set,
#                                   the systemd unit CABINET_UNIT being active. Minimum dwell 500 ms per color, polling 50 ms.
#                                   Usage:  led_controller.py            run the service loop (systemd)
#                                           led_controller.py --status   print inputs, health and the color that would be shown
#                                           led_controller.py --test     bench test: each LED alone, then all colors (stop the service first)
#                                   All settings can be overridden with environment variables (see CONFIG below).
#                                   Status indicator only, not a safety interlock.
# ======================================================================================================================================
import os
import re
import sys
import time
import subprocess
from pathlib import Path


# ---------------------------------------------------------------- CONFIG
def _pins(name, default):
    return tuple(int(p) for p in os.getenv(name, default).split(","))


RGB = _pins("LED_RGB_PINS", "25,8,7")               # LED1 red, green, blue (one GPIO per LED)
PIN_SCAN, PIN_DOOR, PIN_UNLOCK = _pins("LED_INPUT_PINS", "23,17,24")
SCAN_ACTIVE_LEVEL = int(os.getenv("LED_SCAN_ACTIVE_LEVEL", "1"))
DOOR_OPEN_LEVEL = int(os.getenv("LED_DOOR_OPEN_LEVEL", "0"))     # LED1 guide: 0 (LOW) = open. library/door.py reads 1 = open
UNLOCK_ACTIVE_LEVEL = int(os.getenv("LED_UNLOCK_ACTIVE_LEVEL", "1"))
MIN_DWELL = float(os.getenv("LED_MIN_DWELL", "0.5"))
POLL_SLEEP = float(os.getenv("LED_POLL_SLEEP", "0.05"))
HEARTBEAT = Path(os.getenv("CABINET_HEARTBEAT", "/run/cabinet-heartbeat"))
HEARTBEAT_MAX_AGE = float(os.getenv("LED_HEARTBEAT_MAX_AGE", "5"))
MAIN_UNIT = os.getenv("CABINET_UNIT", "")
REQUIRE_HEARTBEAT = os.getenv("REQUIRE_HEARTBEAT", "1") == "1"

COLORS = {'WHITE': (1, 1, 1), 'GREEN': (0, 1, 0), 'YELLOW': (1, 1, 0),
          'BLUE': (0, 0, 1), 'RED': (1, 0, 0), 'OFF': (0, 0, 0)}


# ---------------------------------------------------------------- GPIO (pinctrl, no claim of observed pins)
def pinctrl(*args):
    return subprocess.check_output(['pinctrl', *map(str, args)], text=True, timeout=0.5)


def read_pin(pin):
    text = pinctrl('get', pin)
    match = re.search(r'\|\s*(hi|lo)\b', text)
    if not match:
        raise RuntimeError(f'Unexpected GPIO {pin}: {text}')
    return 1 if match.group(1) == 'hi' else 0


def healthy():
    if MAIN_UNIT:
        result = subprocess.run(['systemctl', 'is-active', '--quiet', MAIN_UNIT], timeout=0.5)
        if result.returncode != 0:
            return False
    try:
        age = time.time() - HEARTBEAT.stat().st_mtime
        return 0 <= age <= HEARTBEAT_MAX_AGE
    except FileNotFoundError:
        # Optional process-only mode (REQUIRE_HEARTBEAT=0); cannot detect a frozen process.
        return bool(MAIN_UNIT) and not REQUIRE_HEARTBEAT


def choose_color(scan, door_open, unlock, ok):
    """Priority table from the guide. All arguments are booleans (already normalised by polarity)."""
    if scan:
        return 'BLUE'
    if door_open:
        return 'YELLOW'
    if unlock:
        return 'GREEN'
    return 'WHITE' if ok else 'RED'


def read_state():
    scan = read_pin(PIN_SCAN) == SCAN_ACTIVE_LEVEL
    door_open = read_pin(PIN_DOOR) == DOOR_OPEN_LEVEL
    unlock = read_pin(PIN_UNLOCK) == UNLOCK_ACTIVE_LEVEL
    return scan, door_open, unlock


def show(color):
    for pin, level in zip(RGB, COLORS[color]):
        pinctrl('set', pin, 'op', 'dh' if level else 'dl')


# ---------------------------------------------------------------- modes
def status():
    scan, door_open, unlock = read_state()
    ok = healthy()
    print(f"scan(BCM{PIN_SCAN})={'ACTIVE' if scan else 'idle'}  door(BCM{PIN_DOOR})={'OPEN' if door_open else 'closed'}  "
          f"unlock(BCM{PIN_UNLOCK})={'UNLOCKED' if unlock else 'locked'}  health={'OK' if ok else 'FAILED'}")
    print(f"LED1 pins: RED=BCM{RGB[0]} GREEN=BCM{RGB[1]} BLUE=BCM{RGB[2]}  -> color: {choose_color(scan, door_open, unlock, ok)}")


def selftest():
    names = ('RED', 'GREEN', 'BLUE')
    for i, name in enumerate(names):          # each LED alone, on its own GPIO
        for pin in RGB:
            pinctrl('set', pin, 'op', 'dl')
        pinctrl('set', RGB[i], 'op', 'dh')
        print(f"{name} LED on BCM{RGB[i]}")
        time.sleep(1)
    for color in ('WHITE', 'YELLOW', 'GREEN', 'BLUE', 'RED'):
        show(color)
        print(color)
        time.sleep(1)
    show('OFF')


def main():
    from systemd import daemon
    current = None
    changed = float('-inf')
    daemon.notify('READY=1')
    while True:
        scan, door_open, unlock = read_state()
        target = choose_color(scan, door_open, unlock, healthy())
        now = time.monotonic()
        if target != current and now - changed >= MIN_DWELL:
            show(target)
            current = target
            changed = time.monotonic()
        daemon.notify('WATCHDOG=1')
        time.sleep(POLL_SLEEP)


if __name__ == '__main__':
    if '--status' in sys.argv:
        status()
    elif '--test' in sys.argv:
        selftest()
    else:
        main()
