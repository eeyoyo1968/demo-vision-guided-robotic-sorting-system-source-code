#!/bin/bash
set -e
source ~/humble_ws/install/setup.bash

echo "Choose a test:"
echo "1) Pick Once with Position Control Only"
echo "2) Pick Once with Force Control"
echo "3) Go Home"
echo "4) Reset Gripper"
echo "5) Gripper Force Release"
echo "6) Repeated Sorting with Position Control Only"
echo "7) Repeated Sorting with Force Control"
read -p "Selection: " choice

cd ~/humble_ws/src/my_ur_description/scripts

case $choice in
  1)
    python3 vision_guided_sorting_brain_once_gripper_client.py
    ;;
  2)
    python3 vision_guided_sorting_brain_once_gripper_client_force_contact.py
    ;;
  3)
    python3 home.py
    ;;
  4)
    python3 careful_gripper_test.py
    ;;
  5)
    python3 force_release2.py
    ;;
  6)
    ./run_picker_position.sh
    ;;
  7)
    ./run_picker_force.sh
    ;;
  *)
    echo "Invalid choice."
    ;;
esac