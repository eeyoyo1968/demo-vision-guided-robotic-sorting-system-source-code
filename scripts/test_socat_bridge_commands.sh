#!/bin/bash

while true; do
  echo "Testing SOCAT bridge..."
  ls -l /tmp/ttyUR
  sudo chmod 666 /tmp/ttyUR 
  python3 -c "import minimalmodbus; i=minimalmodbus.Instrument('/tmp/ttyUR', 9); i.serial.baudrate=115200; i.serial.timeout=1.0; print('Gripper Status:', hex(i.read_register(2000)))"
  python3 ~/humble_ws/src/my_ur_description/scripts/test_gripper_final_fixed_v3.py
  python3 ~/humble_ws/src/my_ur_description/scripts/careful_gripper_test.py
  python3 ~/humble_ws/src/my_ur_description/scripts/force_release2.py
  sleep 1
done