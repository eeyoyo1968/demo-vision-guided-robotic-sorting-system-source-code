
#!/bin/bash
# Description:
#   This script provides START all robot-related processes.

set -e
MODE=$1
ROS_DOMAIN_ID=43
LOG_DIR=/tmp


    echo "==============================="
    echo " Starting Robot System (ROS 2)"
    echo "==============================="


    export ROS_DOMAIN_ID=$ROS_DOMAIN_ID
    source /opt/ros/humble/setup.bash
    source ~/humble_ws/install/setup.bash

    echo "[1/6] Starting Perception Node..."
    ros2 run grasp_perception grasp_node5 > $LOG_DIR/perception.log 2>&1 &
    sleep 5

    echo "[2/6] Starting UR Driver..."
    ros2 launch ur_robot_driver ur_control.launch.py         ur_type:=ur12e         robot_ip:=192.168.2.2         use_fake_hardware:=false         kinematics_params:=./src/my_ur_description/config/ur12e_calibration.yaml         initial_joint_controller:=scaled_joint_trajectory_controller         > $LOG_DIR/ur_driver.log 2>&1 &
    sleep 5

    echo "[3/6] Activating scaled_joint_trajectory_controller..."
    ros2 control switch_controllers         --activate scaled_joint_trajectory_controller         --deactivate joint_trajectory_controller || true
    sleep 2

    echo "[4/6] Launching MoveIt2..."
    ros2 launch ur_moveit_config ur_moveit.launch.py         ur_type:=ur12e         launch_rviz:=true         > $LOG_DIR/moveit.log 2>&1 &
    sleep 5
    
    echo "[5/6] Setting up MoveIt Scene..."
    python3 ~/humble_ws/src/my_ur_description/scripts/setup_moveit_scene2.py         > $LOG_DIR/moveit_scene.log 2>&1 &

    echo "[6/6] Starting the robust Gripper Server Node"
    #echo "~/humble_ws/src/my_ur_description/scripts/start_socat_bridge.sh"
    #echo "python3 ~/humble_ws/src/my_ur_description/scripts/robotiq_gripper_server_robust.py"
    python3 ~/humble_ws/src/my_ur_description/scripts/robotiq_gripper_server_robust.py         > $LOG_DIR/gripper_server.log 2>&1 &
    #python3 ~/humble_ws/src/my_ur_description/scripts/robotiq_gripper_server_robust.py  


    echo ""
    echo "===================================================="
    echo " All ROS2 Nodes systems started successfully!"
    echo " Logs stored in /tmp" 
    echo "===================================================="
