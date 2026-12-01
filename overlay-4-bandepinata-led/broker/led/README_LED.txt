LED1 CONTROLLER - 3 LEDs, one GPIO each          Version 1.0.0.(20)   Author: Saifuddin
=====================================================================================================
Based on "LED1 Controller Guide" (December 2026). Independent cabinet indicator: it only observes the
existing signals and drives the three LED outputs. The broker apps do not write these GPIOs.

LEDS (outputs, active HIGH, one GPIO per LED)
  RED    BCM25  header pin 22
  GREEN  BCM8   header pin 24      (BCM8 / BCM7 are SPI0 chip-select pins: SPI0 must be off)
  BLUE   BCM7   header pin 26

OBSERVED SIGNALS (read with `pinctrl get`, never claimed or reconfigured)
  BCM23  scanning   = reader.py SHUTDOWN_GPIO, HIGH while the reader is on       active HIGH
  BCM17  door       = LOW = open (guide)                                          see DOOR POLARITY
  BCM24  unlock     = library/lock1.py: HIGH = unlocked                           active HIGH
  No other broker code uses BCM25 / 8 / 7.

COLOR PRIORITY
  1 scanning                BLUE    001
  2 door open               YELLOW  110
  3 door closed + unlocked  GREEN   010
  4 locked + healthy        WHITE   111
  5 locked + failed         RED     100
  Each color is shown at least 500 ms. Polling 50 ms. Short pulses may be missed.

DOOR POLARITY (follows the LED1 guide)
  BCM17 LOW = door open, HIGH = door closed (LED_DOOR_OPEN_LEVEL=0, the default).
  NOTE: library/door.py in this broker reads the same pin the other way ("Open" if input == 1) and was NOT changed.
  If the LED shows YELLOW while the door is closed, the wiring is active HIGH: sudo ./install_led.sh --door-open-level 1

HEALTH (RED when locked and not healthy)
  run.py has a heartbeat worker: it touches /run/cabinet-heartbeat every second while the process runs and its
  MQTT client is connected. The LED service also requires send.service to be active (CABINET_UNIT).
  Heartbeat older than 5 s = failed. Failed is the LOWEST priority: scanning / door open / unlocked hide it.

INSTALL (overlay OFF; or before install_all.sh)
  cd /home/alice/broker/led
  sudo ./install_led.sh
  sudo ./check_led.sh                      -> RESULT: ALL OK
  Bench test of each LED and all colors:
     sudo systemctl stop led-controller && sudo python3 led_controller.py --test ; sudo systemctl start led-controller
  If Overlay2 is already installed: disable the overlay (button on :8082), install, enable the overlay again.
  Uninstall: sudo ./remove_led.sh

LOGS / TESTS (from the guide)
  Healthy closed locked = WHITE | unlock = GREEN | open door = YELLOW | close while unlocked = GREEN
  Start scan = BLUE even with door open | stop scan = back to door/lock state
  Stop send.service = RED after ~5 s (idle) | start it = WHITE again
  Kill the LED process = systemd restarts it       journalctl -u led-controller -f

LIMITS (from the guide + this port)
  - Not tested on a real Raspberry Pi: the logic was simulated with a fake pinctrl (priority table, polarity, 500 ms dwell).
  - Status indicator only, not a safety interlock. WHITE = commanded lock state, not verified mechanical lock.
  - If Linux / the whole Pi freezes, the service watchdog cannot recover it (needs a hardware watchdog).
  - Verify the LED driver (common-anode, active-HIGH Darlington, resistor per color, common ground), RGB order 25/8/7, voltages.
  - GPIO levels can stay latched while the service restarts; the startup color is not guaranteed until it runs.
  - Under Overlay2 the service unit lives in /etc (RAM); install it with the overlay OFF so it persists.
