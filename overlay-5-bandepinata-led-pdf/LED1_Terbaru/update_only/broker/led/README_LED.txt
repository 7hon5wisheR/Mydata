LED1 CONTROLLER - Version 1.0.0.(22)   Author: Saifuddin
=====================================================================================================
Built from the "LED1 Controller Guide" (December 2026). led_controller.py and led-controller.service are the guide's
program and unit as written. The service observes existing signals and owns only the three RGB outputs.

HARDWARE (guide section 1)
  BCM  pin  role                  active
  23   16   Scanning (observe)    HIGH
  17   11   Door open (observe)   LOW
  24   18   Unlock (observe)      HIGH
  25   22   LED1 red (output)     HIGH
  8    24   LED1 green (output)   HIGH
  7    26   LED1 blue (output)    HIGH
  Assumes RGB order 25/8/7, common-anode LED, active-HIGH low-side Darlington inputs (verify SH7568, current limits,
  supply voltage, common ground; one resistor per color). BCM8/BCM7 are SPI0 chip-select pins: SPI0 must be off.

PRIORITY (guide section 2)
  1 Scan 1                     BLUE    001
  2 Scan 0, Door 0 (open)      YELLOW  110
  3 Scan 0, Door 1, Unlock 1   GREEN   010
  4 Scan 0, Door 1, Unlock 0, Health OK      WHITE  111
  5 Scan 0, Door 1, Unlock 0, Health Failed  RED    100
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

DOOR POLARITY
  The guide: BCM17 LOW = door open (the program has "if not door: YELLOW"). library/door.py in this broker reads the same pin
  the other way (HIGH = open) and was not changed. If the LED is YELLOW while the door is closed, the wiring is active HIGH;
  the only change is that one line (overlay OFF):
     sudo sed -i 's/if not door:/if door:/' /opt/cabinet/led_controller.py ; sudo systemctl restart led-controller
  (also change it in led/led_controller.py so the package stays the same).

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
