#!/bin/bash
# robot_system.sh (v6) — robust Start/Stop/Status/Restart
# Fixes: AMENT_TRACE_SETUP_FILES unbound var under `set -u`; stronger RViz/Servo cleanup
# Usage:
#   ./robot_system.sh start|stop|status|restart [--foreground]

# Be tolerant while sourcing ROS envs (avoid -u); keep -e and pipefail for safety
set -eo pipefail

# --- CONFIG ---
ROS_DOMAIN_ID=${ROS_DOMAIN_ID:-43}
WS=${WS:-$HOME/humble_ws}
LOG_DIR=${LOG_DIR:-/tmp}
UR_IP=${UR_IP:-192.168.2.2}
UR_TYPE=${UR_TYPE:-ur12e}
CALIB_FILE=${CALIB_FILE:-$WS/src/my_ur_description/config/ur12e_calibration.yaml}
PID_FILE=${PID_FILE:-/tmp/robot_system.pids}
FOREGROUND=false
[[ "${2:-}" == "--foreground" ]] && FOREGROUND=true

# --- COLORS ---
if [ -t 1 ]; then RED='\033[0;31m'; GRN='\033[0;32m'; YLW='\033[1;33m'; NC='\033[0m'; else RED=''; GRN=''; YLW=''; NC=''; fi
log(){ echo -e "${GRN}$*${NC}"; }
warn(){ echo -e "${YLW}$*${NC}"; }
err(){ echo -e "${RED}$*${NC}"; }

req() { command -v "$1" >/dev/null 2>&1; }
filex() { [ -f "$1" ]; }

# Source ROS env safely even if AMENT_* vars are unset
source_env(){
  export ROS_DOMAIN_ID
  # Temporarily allow unset variables during sourcing
  set +u
  # Ensure AMENT_TRACE_SETUP_FILES exists to placate setup scripts under some shells
  export AMENT_TRACE_SETUP_FILES=${AMENT_TRACE_SETUP_FILES:-}
  # shellcheck disable=SC1091
  source /opt/ros/humble/setup.bash
  # shellcheck disable=SC1091
  [ -f "$WS/install/setup.bash" ] && source "$WS/install/setup.bash"
  set -u || true 2>/dev/null || true
}

preflight(){
  log "[Preflight] WS=$WS | ROS_DOMAIN_ID=$ROS_DOMAIN_ID | DISPLAY=${DISPLAY:-<empty>}"
  req ros2 || { err "ros2 not found on PATH (after sourcing)"; exit 1; }
  filex /opt/ros/humble/setup.bash || { err "/opt/ros/humble/setup.bash missing"; exit 1; }
  filex "$CALIB_FILE" || warn "Calibration file missing: $CALIB_FILE"
  if [ -z "${DISPLAY:-}" ]; then warn "DISPLAY is empty; RViz windows may not appear"; fi
}

# Start a command with explicit env sourcing in the *same* shell/session
start_bg(){
  local name="$1"; shift
  local cmd="$*"
  if $FOREGROUND; then
    log "[FG] $name → $cmd"
    ( source_env; eval "$cmd" )
  else
    setsid bash -c "set +u; export AMENT_TRACE_SETUP_FILES=; source /opt/ros/humble/setup.bash; [ -f '$WS/install/setup.bash' ] && source '$WS/install/setup.bash'; export ROS_DOMAIN_ID=$ROS_DOMAIN_ID; $cmd" &
    local pid=$!
    sleep 0.3
    local pgid
    pgid=$(ps -o pgid= -p "$pid" 2>/dev/null | tr -d ' ' || true)
    echo "$name:$pid:$pgid" >> "$PID_FILE"
    log "[BG] $name (pid=$pid pgid=${pgid:-?})"
  fi
}

kill_tree(){
  local pid="$1"; local sig="${2:-TERM}"
  [ -z "$pid" ] && return 0
  local pgid
  pgid=$(ps -o pgid= -p "$pid" 2>/dev/null | tr -d ' ' || true)
  [ -n "$pgid" ] && kill -s "$sig" -"$pgid" 2>/dev/null || true
  for c in $(pgrep -P "$pid" 2>/dev/null || true); do kill_tree "$c" "$sig"; done
  kill -s "$sig" "$pid" 2>/dev/null || true
}

start(){
  : > "$PID_FILE"
  source_env
  preflight

  start_bg ur_driver \
    "ros2 launch ur_robot_driver ur_control.launch.py ur_type:=$UR_TYPE robot_ip:=$UR_IP use_fake_hardware:=false kinematics_params:=$CALIB_FILE initial_joint_controller:=scaled_joint_trajectory_controller > $LOG_DIR/ur_driver.log 2>&1"

  sleep 3
  (ros2 control switch_controllers --activate scaled_joint_trajectory_controller --deactivate joint_trajectory_controller || true) >/dev/null 2>&1 || true

  start_bg moveit \
    "ros2 launch ur_moveit_config ur_moveit.launch.py ur_type:=$UR_TYPE launch_rviz:=true > $LOG_DIR/moveit.log 2>&1"

  start_bg grasp_node5 \
    "ros2 run grasp_perception grasp_node5 > $LOG_DIR/perception.log 2>&1"

  start_bg gripper_server \
    "python3 $WS/src/my_ur_description/scripts/robotiq_gripper_server2.py > $LOG_DIR/gripper_server.log 2>&1"

  start_bg moveit_scene \
    "python3 $WS/src/my_ur_description/scripts/setup_moveit_scene2.py > $LOG_DIR/moveit_scene.log 2>&1"

  log "All components started. Logs in $LOG_DIR"
}

stop(){
  source_env
  warn "Stopping robot system..."

  if [ -f "$PID_FILE" ]; then
    tac "$PID_FILE" | while IFS=: read -r name pid pgid; do [ -n "$pid" ] && kill_tree "$pid" INT; done; sleep 0.5
    tac "$PID_FILE" | while IFS=: read -r _ pid _; do [ -n "$pid" ] && kill_tree "$pid" TERM; done; sleep 0.5
    tac "$PID_FILE" | while IFS=: read -r _ pid _; do [ -n "$pid" ] && kill_tree "$pid" KILL; done
    rm -f "$PID_FILE"
  fi

  # Kill RViz stubbornly
  pkill -x rviz2 2>/dev/null || true; sleep 0.2; pgrep -x rviz2 >/dev/null && pkill -9 -x rviz2 || true

  # Pattern sweep
  PATTERNS=(
    "ros2 launch ur_robot_driver ur_control.launch.py"
    "ros2 launch ur_moveit_config ur_moveit.launch.py"
    "grasp_perception grasp_node5" "grasp_node5"
    "robotiq_gripper_server2.py" "setup_moveit_scene2.py"
    "move_group" "servo_node_main"
    "robot_state_publisher" "robot_state_hel" "robot_state_pub"
    "controller_manager" "controller_stop" "controller_stopper"
    "urscript_interface" "urscript_interf"
    "trajectory_executor" "trajectory_unti" "scaled_joint_trajectory"
    "dashboard_client" "ur_ros2_control_node"
  )
  for sig in INT TERM KILL; do
    for pat in "${PATTERNS[@]}"; do
      pgrep -fa "$pat" | awk '{print $1}' | xargs -r -I{} bash -c 'kill -s '"$sig"' {} 2>/dev/null || true'
    done
    sleep 0.3
  done

  # Kill any background ros2 launch wrappers lingering
  for sig in TERM KILL; do
    pgrep -fa "ros2 launch" | awk '{print $1}' | xargs -r -I{} bash -c 'kill -s '"$sig"' {} 2>/dev/null || true'
    sleep 0.2
  done

  # Final sweep for workspace python nodes
  pgrep -fa "python3 .*$WS/src/my_ur_" | awk '{print $1}' | xargs -r kill -TERM 2>/dev/null || true
  sleep 0.2
  pgrep -fa "python3 .*$WS/src/my_ur_" | awk '{print $1}' | xargs -r kill -KILL 2>/dev/null || true

  warn "Verification (should be empty):"
  ps aux | egrep -E "(grasp_node5|move_group|rviz2|servo_node_main|robotiq_gripper_server|urscript|dashboard_client|controller|robot_state_|trajectory_|ur_ros2_control|ur_robot_driver)" | egrep -v egrep || true
}

status(){
  source_env
  echo "Active processes (if any):"
  ps aux | egrep -E "(grasp_node5|move_group|rviz2|servo_node_main|robotiq_gripper_server|urscript|dashboard_client|controller|robot_state_|trajectory_|ur_ros2_control|ur_robot_driver)" | egrep -v egrep || true
}

case "${1:-status}" in
  start) start ;;
  stop)  stop  ;;
  status) status ;;
  restart) stop; sleep 1; start ;;
  *) echo "Usage: $0 {start|stop|status|restart} [--foreground]"; exit 1 ;;
 esac
