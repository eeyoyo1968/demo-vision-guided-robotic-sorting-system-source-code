import rclpy
from rclpy.node import Node
from std_msgs.msg import Int32
import minimalmodbus
import time

class RobotiqGripperServer(Node):
    def __init__(self):
        super().__init__('robotiq_gripper_server')
        
        self.init_gripper()

        self.sub = self.create_subscription(Int32, 'gripper_command', self.listener_callback, 10)
        # Heartbeat helps keep the RS485 line active
        self.timer = self.create_timer(1.0, self.maintain_heartbeat)

    def init_gripper(self):
        try:
            self.gripper = minimalmodbus.Instrument('/tmp/ttyUR', 9)
            self.gripper.serial.baudrate = 115200
            self.gripper.serial.timeout = 0.5
            # KEY FIX: Clear buffers to prevent "Too short response" errors
            self.gripper.clear_buffers_before_each_transaction = True
    
            self.get_logger().info("--- Robust Initialization Starting ---")
            
            # 1. Force Deactivation (Drop Tension)
            self.get_logger().info("Dropping Tension (Resetting)...")
            try:
                self.gripper.write_register(1000, 0x0000)
            except:
                pass # Ignore response errors during reset
            time.sleep(2.0) 
            
            # 2. Re-Activation
            self.get_logger().info("Re-activating Gripper...")
            self.gripper.write_register(1000, 0x0100)
            self.get_logger().info("Waiting 4s for Activation Sweep...")
            time.sleep(4.0) 
            
            self.get_logger().info("Gripper Server Online (Method: force_release2 logic)")
        except Exception as e:
            self.get_logger().error(f"Hardware Initialization Failed: {e}")

    def listener_callback(self, msg):
        try:
            pos = msg.data
            # Standard payload used in your working test scripts
            payload = [0x0900, pos, 0x6432] 
            self.get_logger().info(f"Moving to: {pos}")
            self.gripper.write_registers(1000, payload)
        except Exception as e:
            self.get_logger().error(f"Write failed. Attempting quick recovery...")
            # If a write fails, try to re-clear buffers
            self.gripper.clear_buffers_before_each_transaction = True

    def maintain_heartbeat(self):
        try:
            self.gripper.read_register(2000) 
        except Exception:
            pass

def main():
    rclpy.init()
    node = RobotiqGripperServer()
    try:
        rclpy.spin(node)
    except KeyboardInterrupt:
        pass
    finally:
        node.destroy_node()
        rclpy.shutdown()

if __name__ == '__main__':
    main()