Overlay2 1.0.0.(16) - Saifuddin
Volatile SD (overlay) + persistent store for config.json and conf.d/bridge.conf: /boot/firmware/broker (default) or a USB ext4 drive (--usb). Hostname + IP restored at boot.
Install:  
cd ~/broker/overlay2
sudo bash ./install_all.sh

after install (rpi reboot 2x, RESULT: ALL OK
LED1 controller (3 LEDs, BCM25/8/7): see led/README_LED.txt  ->  cd led && sudo ./install_led.sh
