#!/usr/bin/env bash
set -euo pipefail
# ↑ CHANGED: 新脚本统一风格，防止未定义变量 / 管道错误

# =======================
# Config
# =======================
BASE_NAME="hanger/hanger_v0" 

# 确保输出目录存在
# ↑ CHANGED: 老脚本默认目录已存在，新脚本里显式 mkdir -p
mkdir -p "$(dirname "$BASE_NAME")"

# =======================
# Find next available index
# =======================
idx=0
while [[ -f "${BASE_NAME}_$(printf "%03d" "$idx").bag" ]]; do
  idx=$((idx+1))
done
# ↑ UNCHANGED: 编号查找逻辑和老脚本一致（只是写法更稳健）

# =======================
# Topics to record
# =======================
TOPICS=(
  # ---------------------------------------------------
  # Robot state (UNCHANGED)
  # ---------------------------------------------------
  /robot/arm_left/end_pose
  /robot/arm_right/end_pose
  /robot/arm_left/joint_states_single
  /robot/arm_right/joint_states_single
  /robot/arm_left/pos_cmd
  /robot/arm_right/pos_cmd

  # ---------------------------------------------------
  # Teleop
  # ---------------------------------------------------
  /teleop/arm_left/joint_states_single     # CHANGED: 保留 joint_states
  /teleop/arm_right/joint_states_single    # CHANGED: 保留 joint_states
  # /teleop/arm_left/end_pose               # REMOVED: 新设备脚本已不再使用
  # /teleop/arm_right/end_pose              # REMOVED: 新设备脚本已不再使用

  # ---------------------------------------------------
  # Fisheye cameras (NEW DEVICE)
  # 替代原 realsense left / right
  # ---------------------------------------------------
  /fisheye_left/image_raw/compressed       # NEW DEVICE
  /fisheye_right/image_raw/compressed      # NEW DEVICE
  /fisheye_left/camera_info                # NEW DEVICE
  /fisheye_right/camera_info               # NEW DEVICE

  # ---------------------------------------------------
  # Realsense top (UNCHANGED)
  # ---------------------------------------------------
  /realsense_top/color/image_raw/compressed
  /realsense_top/aligned_depth_to_color/image_raw/compressed
  /realsense_top/color/camera_info
  /realsense_top/aligned_depth_to_color/camera_info

  # ---------------------------------------------------
  # Wide top camera (NEW DEVICE)
  # ---------------------------------------------------
  /wide_top/image_raw/compressed            # NEW DEVICE
  /wide_top/camera_info                     # NEW DEVICE

  # ---------------------------------------------------
  # Old realsense left / right (REMOVED)
  # ---------------------------------------------------
  # /realsense_left/color/image_raw/compressed
  # /realsense_right/color/image_raw/compressed
  # /realsense_left/aligned_depth_to_color/image_raw/compressed
  # /realsense_right/aligned_depth_to_color/image_raw/compressed
  # /realsense_left/color/camera_info
  # /realsense_right/color/camera_info
  # /realsense_left/aligned_depth_to_color/camera_info
  # /realsense_right/aligned_depth_to_color/camera_info
)

# =======================
# UI
# =======================
echo "=== Simple rosbag episodic recorder (HANGER, new device) ==="
echo "当前目录: $(pwd)"
echo "文件前缀: ${BASE_NAME}_XXX.bag"
echo "下一条 index: $(printf "%03d" "$idx")"
echo "操作说明："
echo "  回车     : 开始录制 / 停止录制"
echo "  录完后 n : 保留该条并进入下一条"
echo "  录完后 r : 覆盖该条（删除重录）"
echo "  录完后 q : 退出脚本"
echo "==========================================================="
echo
# ↑ UNCHANGED: 交互逻辑与老 hanger 脚本一致

# =======================
# Main loop
# =======================
while true; do
  bag_name="${BASE_NAME}_$(printf "%03d" "$idx").bag"

  echo "准备录制轨迹 index = $idx  ->  $bag_name"
  read -p "按回车开始录制（q 退出）: " cmd
  if [[ "${cmd:-}" == "q" ]]; then
    echo "退出。"
    exit 0
  fi

  echo
  echo "[REC] 开始录制到: $bag_name"
  echo "      rosbag record -O \"$bag_name\" --bz2 -b 4096 <topics...>"
  echo

  # CHANGED: 使用 TOPICS 数组（新脚本统一写法，避免漏 topic）
  rosbag record -O "$bag_name" --bz2 -b 4096 "${TOPICS[@]}" &
  BAG_PID=$!

  echo "[REC] rosbag PID = $BAG_PID"
  echo "[REC] 现在可以开始遥操作。录完后按回车停止。"
  read -p "" _

  echo "[REC] 正在停止 rosbag (SIGINT)..."
  kill -INT "$BAG_PID" 2>/dev/null || true
  wait "$BAG_PID" 2>/dev/null || true
  # ↑ CHANGED: 增加 || true，避免 rosbag 已退出导致脚本被 set -e 中断

  if [[ ! -f "$bag_name" ]]; then
    echo "[WARN] 找不到 $bag_name，可能录制失败，这一条将重录。"
    continue
  fi

  echo
  echo "录制完成: $bag_name"
  echo "选择： n = 下一条   r = 覆盖重录本条   q = 退出"
  read -p "[n / r / q]: " post

  case "${post:-}" in
    r|R)
      echo "[DEL] 删除 $bag_name，准备重录 index = $idx"
      rm -f "$bag_name"
      ;;
    q|Q)
      echo "退出。"
      exit 0
      ;;
    *)
      idx=$((idx+1))
      ;;
  esac

  echo
done