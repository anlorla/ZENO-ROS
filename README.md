# NPM-Ros Hardware Setup & Launch Guide

---

## 1. Hardware Connection

### 1.1 CAN Bus Wiring

CAN USB adapter wire color definitions:

| Color | Signal | Description |
|-------|--------|-------------|
| **Blue** | CAN_L | CAN Low signal line |
| **Yellow** | CAN_H | CAN High signal line |

> **Warning:** Make sure the wire colors are connected correctly. Reversed connections will cause communication failure.

### 1.2 Zero-Point Calibration

The robotic arm requires zero-point calibration before use. Use the host computer software to configure:

1. Connect the robotic arm power and CAN communication cable
2. Open the host computer software (upper computer)
3. Follow the software instructions to complete zero-point calibration
4. Save the configuration

---

## 2. Network Configuration

### 2.1 Configure ROS_MASTER_URI

Edit `~/.bashrc` file and add or modify the following:

```bash
# If this machine is the ROS Master (robot side)
export ROS_MASTER_URI=http://robot:11311
export ROS_HOSTNAME=robot

# If this machine is the slave (teleop side)
export ROS_MASTER_URI=http://robot:11311
export ROS_HOSTNAME=teleop
```

Apply the configuration:

```bash
source ~/.bashrc
```

### 2.2 Configure /etc/hosts for Name Resolution

Edit the `/etc/hosts` file to add IP address mappings for machines in the LAN:

```bash
sudo nano /etc/hosts
```

Add the following content (modify IP addresses according to your actual setup):

```
# ROS multi-machine communication
192.168.1.100    robot      # Robot side hostname
192.168.1.101    teleop     # Teleop side hostname
```

> **Note:** Both machines need to add the above configuration in their `/etc/hosts` file to ensure they can access each other by hostname.

Verify the configuration:

```bash
ping robot
ping teleop
```

---

## 3. Camera Setup

### Fisheye Camera Setup on Linux (Left/Right)

This section records how to use and configure a dual fisheye camera pair on Linux, including stable device naming, setting resolution/FPS, preview commands, and making the configuration persistent across reboots.

---

### 3.1 List Devices

```bash
v4l2-ctl --list-devices
```

### 3.2 Device naming (do NOT rely on `/dev/videoX`)

```bash
udevadm info -q all -n /dev/videoX | grep -E "ID_PATH=|ID_SERIAL=|ID_MODEL
=|DEVNAME="
```

```bash
sudo tee /etc/udev/rules.d/99-fisheye.rules >/dev/null <<'EOF'
SUBSYSTEM=="video4linux", ENV{ID_PATH}=="pci-0000:00:14.0-usb-0:3:1.0",  SYMLINK+="fisheye_left"
SUBSYSTEM=="video4linux", ENV{ID_PATH}=="pci-0000:00:14.0-usb-0:13:1.0", SYMLINK+="fisheye_right"
SUBSYSTEM=="video4linux", ENV{ID_PATH}=="pci-0000:00:14.0-usb-0:12:1.0", SYMLINK+="wide_top"
EOF

sudo udevadm control --reload-rules
sudo udevadm trigger

ls -l /dev/fisheye_left /dev/fisheye_right /dev/wide_top
```

`/dev/videoX` indices can change after reboot or replug. Use stable symlinks instead.

Current stable names:

- **Left fisheye:** `/dev/fisheye_left`
- **Right fisheye:** `/dev/fisheye_right`

All scripts and applications should use these paths.

---

### 3.3 Install required tools

```bash
sudo apt-get update
sudo apt-get install -y v4l-utils ffmpeg
```

---

### 3.4 Check supported formats and resolutions (recommended once)

```bash
v4l2-ctl -d /dev/fisheye_left  --list-formats-ext
v4l2-ctl -d /dev/fisheye_right --list-formats-ext
```

Look for support for:

- `640x480`
- Pixel formats: `MJPG` (preferred) or `YUYV`

---

### 3.5 Set target capture parameters: 640×480 @ 30 FPS

Important:

- `--set-fmt-video` and `--set-parm` are **v4l2-ctl** options, not ffplay options.
- If you use multi-line commands, the backslash `\` must be the last character on the line (no trailing spaces).

#### 3.5.1 Preferred: MJPG

**Left**

```bash
v4l2-ctl -d /dev/fisheye_left \
  --set-fmt-video=width=640,height=480,pixelformat=MJPG \
  --set-parm=30
```

**Right**

```bash
v4l2-ctl -d /dev/fisheye_right \
  --set-fmt-video=width=640,height=480,pixelformat=MJPG \
  --set-parm=30
```

**Wide Top**

```bash
v4l2-ctl -d /dev/wide_top \
  --set-fmt-video=width=640,height=480,pixelformat=MJPG \
  --set-parm=30
```

#### 3.5.2 If MJPG is not supported: YUYV

**Left**

```bash
v4l2-ctl -d /dev/fisheye_left  --set-fmt-video=width=640,height=480,pixelformat=YUYV --set-parm=30
```

**Right**

```bash
v4l2-ctl -d /dev/fisheye_right --set-fmt-video=width=640,height=480,pixelformat=YUYV --set-parm=30
```

---

### 3.6 Verify that settings took effect

```bash
v4l2-ctl -d /dev/fisheye_left  --get-fmt-video --get-parm
v4l2-ctl -d /dev/fisheye_right --get-fmt-video --get-parm
```

You should see `Width/Height: 640/480` and approximately `30 fps`.

---

### 3.7 Preview video (ffplay)

#### 3.7.1 MJPG preview

**Left**

```bash
ffplay -f v4l2 -input_format mjpeg -video_size 640x480 -framerate 30 -i /dev/fisheye_left
```

**Right**

```bash
ffplay -f v4l2 -input_format mjpeg -video_size 640x480 -framerate 30 -i /dev/fisheye_right
```

#### 3.7.2 YUYV preview

**Left**

```bash
ffplay -f v4l2 -input_format yuyv422 -video_size 640x480 -framerate 30 -i /dev/fisheye_left
```

**Right**

```bash
ffplay -f v4l2 -input_format yuyv422 -video_size 640x480 -framerate 30 -i /dev/fisheye_right
```

---

### 3.8 Is this permanent?

Usually **not** permanent.

Many UVC cameras revert to default settings after reboot, replug, or when applications reopen the device. To make it "persistent", run the configuration automatically at boot.

---

### 3.9 Make settings persistent at boot (systemd recommended)

This will configure both cameras to `640x480@30 (MJPG)` on every boot.

#### 3.9.1 Create a setup script

```bash
sudo tee /usr/local/bin/fisheye_setup.sh >/dev/null <<'EOF'
#!/usr/bin/env bash
set -e

LEFT=/dev/fisheye_left
RIGHT=/dev/fisheye_right

# 640x480 @ 30fps, MJPG
v4l2-ctl -d "$LEFT"  --set-fmt-video=width=640,height=480,pixelformat=MJPG --set-parm=30
v4l2-ctl -d "$RIGHT" --set-fmt-video=width=640,height=480,pixelformat=MJPG --set-parm=30
EOF

sudo chmod +x /usr/local/bin/fisheye_setup.sh
```

> If your camera requires YUYV, replace `pixelformat=MJPG` with `pixelformat=YUYV` in the script.

#### 3.9.2 Create a systemd service

```bash
sudo tee /etc/systemd/system/fisheye-setup.service >/dev/null <<'EOF'
[Unit]
Description=Set fisheye cameras to 640x480@30 (MJPG)
After=dev-fisheye_left.device dev-fisheye_right.device
Wants=dev-fisheye_left.device dev-fisheye_right.device

[Service]
Type=oneshot
ExecStart=/usr/local/bin/fisheye_setup.sh
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF
```

#### 3.9.3 Enable and run now

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now fisheye-setup.service
systemctl status fisheye-setup.service --no-pager
```

#### 3.9.4 Verify after reboot

```bash
v4l2-ctl -d /dev/fisheye_left  --get-fmt-video --get-parm
v4l2-ctl -d /dev/fisheye_right --get-fmt-video --get-parm
```

---

### 3.10 Next step (recommended): fisheye calibration

For SLAM, stitching, measurement, or any geometry-sensitive task, calibrate using the OpenCV **fisheye** model and store intrinsic parameters (K, D). Use them for rectification/undistortion in your application (or publish them via `camera_info` in ROS).

---

### 3.11 Camera Topics

Available camera topics:

**Image topics:**
- `/fisheye_left/image_raw/compressed`
- `/fisheye_right/image_raw/compressed`
- `/realsense_top/color/image_raw/compressed`
- `/wide_top/image_raw/compressed`

**Camera info topics:**
- `/fisheye_left/camera_info`
- `/fisheye_right/camera_info`
- `/wide_top/camera_info`

---

## 4. Launch Commands

### Step 1: Robot Side

```bash
roslaunch robot_setup start_robot_all.launch \
  left_can_port:=can_left \
  right_can_port:=can_right \
  enable_dual_arm:=true \
  enable_cameras:=true \
  enable_gravity_compensation:=true \
  enable_handeye_tf:=true
```

### Step 2: Teleop Side

```bash
roslaunch teleop_setup start_teleop_all.launch \
  left_can_port:=can_left \
  right_can_port:=can_right \
  auto_enable:=true \
  enable_dual_arm:=true
```

### Step 3: Gravity Compensation Node (Robot Side)

After the robot side is launched, run:

```bash
rosrun piper_ctrl piper_gravity_compensation_node.py
```

> **Note:** This node must be run in the `zeno-py39` conda environment.

---

## 5. Troubleshooting

### 5.1 `import rospkg` fails in conda environment

If you encounter issues importing `rospkg`:

```bash
conda deactivate
which python3
```

The output should be:
```
/usr/bin/python3
```

If not, make sure you are using the system Python instead of conda Python for ROS-related tasks.

### 5.2 "Command not found" after using backslashes

Most commonly caused by:

- Using `v4l2-ctl` options with `ffplay` (wrong tool), or
- Having a space after `\` at end of line.

Correct multi-line pattern:

```bash
ffplay -f v4l2 \
  -input_format mjpeg \
  -video_size 640x480 \
  -framerate 30 \
  -i /dev/fisheye_left
```

### 5.3 `Invalid argument` when setting format

The camera does not support that combination of format/resolution/FPS. Check:

```bash
v4l2-ctl -d /dev/fisheye_left --list-formats-ext
```

and choose a supported pixel format and resolution.

### 5.4 Permission denied opening the camera

```bash
sudo usermod -aG video $USER
# Log out and log in again
```
