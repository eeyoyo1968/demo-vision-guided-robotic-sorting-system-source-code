#!/bin/bash

echo "Killing ROS 2 and UR processes..."

# Kill ROS 2 launch processes
pkill -f ros2

# Kill perception
pkill -f grasp_node5

# Kill MoveIt2 and UR driver
pkill -f ur_robot_driver
pkill -f move_group

# Kill gripper server
pkill -f robotiq_gripper_server

# Kill SOCAT bridge
pkill -f start_socat_bri
pkill -f socat

# Kill UR driver helper tasks
pkill -f dashboard_client
pkill -f controller
pkill -f urscript
pkill -f robot_state_pub
pkill -f trajectory

echo "All robot-related processes terminated."
``