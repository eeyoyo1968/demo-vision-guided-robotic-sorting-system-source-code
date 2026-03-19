#!/bin/bash
# robot_system.sh (FINAL MERGED + FIXED)
# Start = from robot_system1.sh (stable)
# Stop  = from robot_system.sh v6 (robust)
# Gripper server NOT auto-started.

set -eo pipefail
MODE=${1:-status}
ROS_DOMAIN_ID=43
LOG_DIR=/tmp
WS=$HOME/humble_ws
CALIB_FILE=$WS/src/my_ur_description/config/ur12e_calibration.yaml
PID_FILE=/tmp/robot_system.pids

##############################################
# ENV SETUP (safe sourcing)
##############################################
source_env() {
    export ROS_DOMAIN_ID
    set +u
    export AMENT_TRACE_SETUP_FILES=${AMENT_TRACE_SETUP_FILES:-}
    source /opt/ros/humble/setup.bash
    [ -f "$WS/install/setup.bash" ] && source "$WS/install/setup.bash"
    set -u 2>/dev/null || true
}

##############################################
# START (stable original sequence)
##############################################
start_robot_system() {
    echo "==============================="
    echo " Starting Vision-Guided Robot System"
    echo "==============================="

    : > $PID_FILE
    source_env

    echo "[1/6] Starting UR Driver..."
    ros2 launch ur_robot_driver ur_control.launch.py \
        ur_type:=ur12e \
        robot_ip:=192.168.2.2 \
        use_fake_hardware:=false \
        kinematics_params:=$CALIB_FILE \
        initial_joint_controller:=scaled_joint_trajectory_controller \
        > $LOG_DIR/ur_driver.log 2>&1 &
    echo "ur_driver:$!:?" >> $PID_FILE

    #########################################################
    # NEW: Wait until controller services are available
    #########################################################
    echo "[2/6] Waiting for controller_manager services..."
    timeout 30 bash -c "until ros2 service list | grep -q '/controller_manager/switch_controller'; do sleep 1; done" \
        || echo "WARNING: controller_manager not ready after 30s"

    echo "[2/6] Activating scaled_joint_trajectory_controller..."
    ros2 control switch_controllers \
        --activate scaled_joint_trajectory_controller \
        --deactivate joint_trajectory_controller || true
    sleep 2

    echo "[3/6] Launching MoveIt2..."
    ros2 launch ur_moveit_config ur_moveit.launch.py \
        ur_type:=ur12e \
        launch_rviz:=true \
        > $LOG_DIR/moveit.log 2>&1 &
    echo "moveit:$!:?" >> $PID_FILE
    sleep 5

    echo "[4/6] Starting Perception Node (grasp_node5)..."
    ros2 run grasp_perception grasp_node5 \
        > $LOG_DIR/perception.log 2>&1 &
    echo "grasp:$!:?" >> $PID_FILE

    echo "[5/6] Setting up MoveIt Scene..."
    python3 $WS/src/my_ur_description/scripts/setup_moveit_scene2.py \
        > $LOG_DIR/moveit_scene.log 2>&1 &
    echo "scene:$!:?" >> $PID_FILE

    echo ""
    echo "===================================================="
    echo " All systems started successfully!"
    echo " Gripper server NOT auto-started."
    echo " Start it manually using:"
    echo "   python3 $WS/src/my_ur_description/scripts/robotiq_gripper_server2.py"
    echo "===================================================="
}

##############################################
# STOP (fully robust)
##############################################
kill_tree() {
    local pid="$1"
    local sig="${2:-TERM}"
    [ -z "$pid" ] && return 0
    local pgid
    pgid=$(ps -o pgid= -p "$pid" 2>/dev/null | tr -d ' ')
    [ -n "$pgid" ] && kill -s "$sig" -"$pgid" 2>/dev/null || true
    for c in $(pgrep -P "$pid" 2>/dev/null || true); do kill_tree "$c" "$sig"; done
    kill -s "$sig" "$pid" 2>/dev/null || true
}

stop_robot_system() {
    source_env
    echo "==============================="
    echo " Stopping Robot System (clean)"
    echo "==============================="

    if [ -f "$PID_FILE" ]; then
        tac "$PID_FILE" | while IFS=: read -r n pid g; do kill_tree "$pid" INT; done
        sleep 0.3
        tac "$PID_FILE" | while IFS=: read -r _ pid _; do kill_tree "$pid" TERM; done
        sleep 0.3
        tac "$PID_FILE" | while IFS=: read -r _ pid _; do kill_tree "$pid" KILL; done
        rm -f "$PID_FILE"
    fi

    echo "[Extra] Killing RViz and Servo..."
    pkill -x rviz2 || true
    pkill -9 -x rviz2 || true
    pkill -f servo_node_main || true

    echo "[Extra] Pattern cleanup..."
    PATTERNS=(
        "ros2 launch ur_robot_driver"
        "ros2 launch ur_moveit_config"
        "grasp_perception grasp_node5"
        "move_group"
        "robot_state_"
        "ur_ros2_control"
    )
    for sig in INT TERM KILL; do
        for pat in "${PATTERNS[@]}"; do
            pgrep -fa "$pat" | awk '{print $1}' | xargs -r kill -s $sig || true
        done
        sleep 0.2
    done

    echo "[Extra] Killing workspace python nodes..."
    pgrep -fa "python3 .*my_ur_" | awk '{print $1}' | xargs -r kill -TERM || true
    sleep 0.2
    pgrep -fa "python3 .*my_ur_" | awk '{print $1}' | xargs -r kill -KILL || true

    echo "Cleanup complete."
}

##############################################
# STATUS
##############################################
status_system() {
    source_env
    echo "Active processes:"
    ps aux | egrep -E "(grasp_node5|move_group|rviz2|servo_node_main|ur_robot_driver)" | grep -v grep || true
}

##############################################
# MAIN SWITCH
##############################################
case "$MODE" in
  start)   start_robot_system ;;
  stop)    stop_robot_system ;;
  status)  status_system ;;
  restart) stop_robot_system; sleep 1; start_robot_system ;;
  *) echo "Usage: $0 start|stop|status|restart" ;;
esac