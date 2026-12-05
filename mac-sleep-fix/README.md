# Disable PCIe D3cold — Arch Linux

A systemd oneshot service for improving suspend/resume compatibility on the **MacBook Pro 2017 (MacBookPro14,1)** running Arch Linux.

## Table of Contents

1. [Overview](#1-overview)
2. [Understanding the Problem](#2-understanding-the-problem)
3. [What Is D3cold?](#3-what-is-d3cold)
4. [Our Solution](#4-our-solution)
5. [PCI Devices](#5-pci-devices)
6. [Installation](#6-installation)
7. [Verification](#7-verification)
8. [Testing](#8-testing)
9. [Uninstallation](#9-uninstallation)

---

## 1. Overview

This configuration disables PCIe D3cold power-state transitions for selected PCI devices.

On the MacBook Pro 2017, PCIe power management can potentially contribute to suspend/resume compatibility issues.

Instead of applying the settings manually every time, we use a **systemd oneshot service** to configure the devices automatically during system startup.

### Goals

- Improve suspend/resume reliability.
- Prevent selected PCI devices from entering D3cold.
- Apply the configuration automatically at boot.
- Avoid unnecessary scripts running on every suspend/resume cycle.

## 2. Understanding the Problem

Linux uses several power-management mechanisms to reduce hardware power consumption.

PCI devices can transition between different power states. These transitions are normally handled by the Linux kernel and the device's drivers.

However, hardware and firmware implementations do not always behave as expected during these transitions.

On our MacBook, we are investigating whether PCIe D3cold transitions contribute to suspend/resume problems.

Our approach is to disable D3cold for selected PCI devices and test whether this improves system stability.

## 3. What Is D3cold?

D3cold is the lowest PCI device power state.

A PCI device in D3cold has its power removed, meaning it generally requires a full power restoration and reinitialization before it can operate again.

This is useful for power saving, but some hardware configurations can experience problems when devices transition into or out of this state.

Linux exposes a sysfs attribute called:

`/sys/bus/pci/devices/<PCI_DEVICE>/d3cold_allowed`

Its values are:

| Value | Meaning |
|---|---|
| `1` | Allow the device to enter D3cold. |
| `0` | Do not allow the device to enter D3cold. |

By setting this attribute to `0`, we prevent the selected devices from being allowed to enter D3cold.

**Important:** This does not disable all PCIe power management. Devices can still use other supported power states, including D3hot.

## 4. Our Solution

We use a custom systemd oneshot service named:

`disable-d3cold.service`

The service executes a shell loop during system startup and writes `0` to the `d3cold_allowed` attribute of each selected PCI device.

### Why a systemd oneshot service?

The sysfs settings are runtime settings and are not persistent across reboots.

We therefore need a mechanism to reapply them whenever the system starts.

A oneshot service is suitable because:

- It runs a command once during startup.
- It does not need to remain running in the background.
- It applies the configuration automatically.
- `RemainAfterExit=yes` keeps the service marked as active after its command finishes.

We do not need a systemd sleep hook because the configuration is intended to remain in effect throughout the current boot session.

### Service configuration

Location:

`/etc/systemd/system/disable-d3cold.service`

```ini
[Unit]
Description=Disable PCIe D3cold for MacBook suspend compatibility
After=systemd-udev-settle.service
Wants=systemd-udev-settle.service

[Service]
Type=oneshot
ExecStart=/bin/sh -c 'for device in 0000:01:00.0 0000:04:00.0 0000:05:00.0 0000:05:01.0 0000:05:02.0 0000:05:04.0 0000:06:00.0 0000:07:00.0; do file="/sys/bus/pci/devices/$device/d3cold_allowed"; if [ -e "$file" ]; then echo 0 > "$file"; fi; done'
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
```

## 5. PCI Devices

The service targets the following PCI devices:

| PCI Device | Configuration |
|---|---|
| `0000:01:00.0` | D3cold disabled |
| `0000:04:00.0` | D3cold disabled |
| `0000:05:00.0` | D3cold disabled |
| `0000:05:01.0` | D3cold disabled |
| `0000:05:02.0` | D3cold disabled |
| `0000:05:04.0` | D3cold disabled |
| `0000:06:00.0` | D3cold disabled |
| `0000:07:00.0` | D3cold disabled |

The service checks whether each device's sysfs attribute exists before writing to it.

This allows the service to continue even if an individual device is unavailable.

## 6. Installation

Create the systemd service:

```bash
sudo tee /etc/systemd/system/disable-d3cold.service >/dev/null <<'EOF'
[Unit]
Description=Disable PCIe D3cold for MacBook suspend compatibility
After=systemd-udev-settle.service
Wants=systemd-udev-settle.service

[Service]
Type=oneshot
ExecStart=/bin/sh -c 'for device in 0000:01:00.0 0000:04:00.0 0000:05:00.0 0000:05:01.0 0000:05:02.0 0000:05:04.0 0000:06:00.0 0000:07:00.0; do file="/sys/bus/pci/devices/$device/d3cold_allowed"; if [ -e "$file" ]; then echo 0 > "$file"; fi; done'
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF
```

Reload systemd and enable the service:

```bash
sudo systemctl daemon-reload
sudo systemctl enable --now disable-d3cold.service
```

The service will now execute automatically during subsequent boots.

## 7. Verification

### Check service status

```bash
systemctl status disable-d3cold.service --no-pager
```

### Check PCI device settings

```bash
for device in \
    0000:01:00.0 \
    0000:04:00.0 \
    0000:05:00.0 \
    0000:05:01.0 \
    0000:05:02.0 \
    0000:05:04.0 \
    0000:06:00.0 \
    0000:07:00.0
do
    file="/sys/bus/pci/devices/$device/d3cold_allowed"
    printf '%s: ' "$device"

    if [ -e "$file" ]; then
        cat "$file"
    else
        echo "attribute missing"
    fi
done
```

Expected output for every available device:

```text
0
```

## 8. Testing

After installation, reboot the system:

```bash
sudo reboot
```

After reboot:

1. Verify that the service is active.
2. Verify that the selected devices have `d3cold_allowed=0`.
3. Test suspend using:

   ```bash
   systemctl suspend
   ```

4. Test resume and check whether the system works correctly.
5. Repeat the test using the laptop lid-close and lid-open behavior.

The purpose of these tests is to determine whether preventing D3cold on the selected devices improves suspend/resume reliability.

## 9. Uninstallation

Disable and stop the service:

```bash
sudo systemctl disable --now disable-d3cold.service
```

Remove the service file:

```bash
sudo rm /etc/systemd/system/disable-d3cold.service
```

Reload systemd:

```bash
sudo systemctl daemon-reload
```

The current sysfs values are not automatically restored by removing the service. They will return to their default behavior after reboot.
