from launch import LaunchDescription
from launch.actions import IncludeLaunchDescription, TimerAction
from launch.launch_description_sources import PythonLaunchDescriptionSource
from launch_ros.actions import Node
from ament_index_python.packages import get_package_share_directory
import os

def generate_launch_description():

    # --- 1. UR Driver Launch ---
    ur_driver = IncludeLaunchDescription(
        PythonLaunchDescriptionSource(
            os.path.join(
                get_package_share_directory('ur_robot_driver'),
                'launch/ur_control.launch.py'
            )
        ),
        launch_arguments={
            'ur_type': 'ur12e',
            'robot_ip': '192.168.2.2',
            'use_fake_hardware': 'false',
            'initial_joint_controller': 'scaled_joint_trajectory_controller',
            'kinematics_params': os.path.join(
                os.environ['HOME'],
                'humble_ws/src/my_ur_description/config/ur12e_calibration.yaml'
            )
        }.items()
    )

    # --- 2. Controller activation (same as your bash script) ---
    activate_controller = Node(
        package='controller_manager',
        executable='spawner',
        arguments=['scaled_joint_trajectory_controller', '--activate'],
        output='screen'
    )

    deactivate_joint_controller = Node(
        package='controller_manager',
        executable='spawner',
        arguments=['joint_trajectory_controller', '--deactivate'],
        output='screen'
    )

    # --- 3. MoveIt (delayed to ensure UR driver is ready) ---
    moveit = TimerAction(
        period=5.0,
        actions=[
            IncludeLaunchDescription(
                PythonLaunchDescriptionSource(
                    os.path.join(
                        get_package_share_directory('ur_moveit_config'),
                        'launch/ur_moveit.launch.py'
                    )
                ),
                launch_arguments={
                    'ur_type': 'ur12e',
                    'launch_rviz': 'true'
                }.items()
            )
        ]
    )

    # --- 4. Perception Node ---
    grasp_node = Node(
        package='grasp_perception',
        executable='grasp_node5',
        output='screen'
    )

    # --- 5. Gripper Server ---
    gripper_server = Node(
        package='my_ur_description',
        executable='robotiq_gripper_server2.py',
        output='screen'
    )

    # --- 6. MoveIt Scene Setup ---
    setup_scene = TimerAction(
        period=8.0,
        actions=[
            Node(
                package='my_ur_description',
                executable='setup_moveit_scene2.py',
                output='screen'
            )
        ]
    )

    return LaunchDescription([
        ur_driver,
        activate_controller,
        deactivate_joint_controller,
        grasp_node,
        gripper_server,
        moveit,
        setup_scene
    ])