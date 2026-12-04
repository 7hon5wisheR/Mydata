LED1 CONTROLLER - Version 1.0.0.(23)   Author: Saifuddin
=====================================================================================================
Built from the "LED1 Controller Guide" (December 2026), adjusted to THIS broker's pin levels (the guide's levels for BCM23 and BCM17
differ from the broker). led-controller.service is the guide's unit as written; led_controller.py is the guide's program plus two
marked lines in main() ("# BROKER:"). The service observes existing signals and owns only the three RGB outputs.

HARDWARE (broker levels; guide section 1 differs on BCM23 and BCM17)
  BCM  pin  role                  active (broker)          guide says
  23   16   Scanning (observe)    LOW (reader SHUTDOWN)    HIGH
  17   11   Door open (observe)   HIGH (door.py)           LOW
  24   18   Unlock (observe)      HIGH (lock1.py)          HIGH (same)
  25   22   LED1 red (output)     HIGH
  8    24   LED1 green (output)   HIGH
  7    26   LED1 blue (output)    HIGH
  Assumes RGB order 25/8/7, common-anode LED, active-HIGH low-side Darlington inputs (verify SH7568, current limits,
  supply voltage, common ground; one resistor per color). BCM8/BCM7 are SPI0 chip-select pins: SPI0 must be off.

PRIORITY (guide section 2; pin levels as the broker drives them)
  1 Scan 23 = LOW (scanning)                                  BLUE    001
  2 Scan 23 = HIGH, Door 17 = HIGH (open)                     YELLOW  110
  3 Scan HIGH, Door 17 = LOW (closed), Unlock 24 = HIGH       GREEN   010
  4 Scan HIGH, Door LOW, Unlock LOW, Health OK                WHITE   111
  5 Scan HIGH, Door LOW, Unlock LOW, Health Failed            RED     100
  No power = off. White = commanded lock state, not verified mechanical engagement.

HEALTH (guide section 3): heartbeat mode. The run.py main loop touches /run/cabinet-heartbeat about once per second.
  Missing or older than 5 s = Failed. Failed has the lowest priority.
  /run is owned by root, so install_led.sh pre-creates the file for the application user (tmpfiles.d), which the
  guide allows ("pre-create it with appropriate ownership").

INSTALL
  A) OVERLAY2 - SKIP if it is already installed (check: cd ~/broker/overlay2 && sudo bash ./check_overlay2.sh -> RESULT: ALL OK)
       cd ~/broker/overlay2
       sudo bash ./install_all.sh        (the Pi reboots 2x; run it again after the reboots until RESULT: ALL OK)
  B) LED1 - the overlay must be OFF (button on :8082, or: sudo raspi-config nonint do_overlayfs 1 && sudo reboot)
       copy run.py and the led/ folder into /home/alice/broker
       check SPI0:  grep -i spi /boot/firmware/config.txt ; ls /dev/spidev*
         no output / "No such file" = SPI0 off -> skip.  If on: sudo raspi-config nonint do_spi 1 ; sudo reboot
       cd /home/alice/broker/led
       sudo ./install_led.sh
       sudo systemctl restart send        (so run.py starts the heartbeat)
       sudo ./check_led.sh                -> RESULT: ALL OK
       enable the overlay again (button on :8082, or: sudo raspi-config nonint do_overlayfs 0) and run check_led.sh once more
  Uninstall: sudo ./remove_led.sh (overlay OFF)

PIN POLARITY (why this package differs from the guide)
  Checked in the broker code: library/startstops.py sets GPIO23 (reader SHUTDOWN) LOW while scanning ("Reader enabled") and HIGH when
  idle ("Reader disabled"); library/door.py reads GPIO17 HIGH = Open; library/lock1.py drives GPIO24 HIGH to unlock.
  The guide assumes GPIO23 HIGH = scan and GPIO17 LOW = open. Used as written, the LED would be BLUE all the time at rest.
  The two lines in main() invert scan and door, so choose_color() and the guide's truth table are unchanged.
  Verify on the cabinet (read-only): pinctrl get 23 ; pinctrl get 17   at rest, during a scan and with the door open.
  Expected: 23 = hi at rest / lo while scanning ; 17 = lo with the door closed / hi with the door open.
  If the cabinet reads the other way, remove the matching "# BROKER:" line in /opt/cabinet/led_controller.py and restart led-controller.
  Note: reader.py power_cycle_reader() sets GPIO23 HIGH for ~1.5 s during a scan retry, so the LED can show the idle color briefly.

ACCEPTANCE TESTS (guide section 9)
  Healthy, closed, locked = WHITE | Unlock with door closed = GREEN | Open door = YELLOW | Close door while unlocked = GREEN
  Start scanning = BLUE even with door open | Stop scanning = back to the current door/lock state
  Heartbeat expires while idle = RED after timeout and dwell | Heartbeat resumes = WHITE
  Kill the LED process = systemd restarts it | Freeze (SIGSTOP) on a bench unit = watchdog recovery
  Commands: journalctl -u led-controller -f ; systemctl status led-controller

LIMITS (guide sections 3-4)
  Status indicator, not a safety interlock. If Linux or the whole Pi freezes the service watchdog cannot recover it (hardware
  watchdog needed). GPIO levels can stay latched during a restart; the startup color is not guaranteed until the service runs.
  Sequential output writes can briefly show intermediate colors. Short pulses may be missed. Not hardware-tested.
