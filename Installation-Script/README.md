# Arch Linux Installation Script

A personal step-by-step Arch Linux installer for my MacBook.

## 1. Download the Script

Run from the Arch Linux ISO after connecting to Wi-Fi:

```bash
curl -L https://raw.githubusercontent.com/hamzatahir9091/Arch-on-Mac/main/Installation-Script/install-my-arch.sh -o install-my-arch.sh
```

## 2. Make It Executable

```bash
chmod +x install-my-arch.sh
```

## 3. Run the Installer

```bash
./install-my-arch.sh
```

Follow the instructions and press Enter to execute each command individually.

## 4. Verify Installation

After the installation completes and you boot into your newly installed Arch Linux system, run these commands to verify the configuration.

### Hostname and Timezone

```bash
hostnamectl
timedatectl
```

### Locale

```bash
cat /etc/locale.conf
grep '^en_US.UTF-8 UTF-8' /etc/locale.gen
locale -a
```

### Keyboard

```bash
cat /etc/vconsole.conf
localectl status
```

### Hosts Configuration

```bash
cat /etc/hosts
```

### User and Sudo

```bash
id ha
sudo -l -U ha
visudo -c
```

Replace `ha` with the username you selected during installation if different.

### NetworkManager

```bash
systemctl is-enabled NetworkManager
systemctl status NetworkManager
```

### GRUB

```bash
ls -lh /boot/grub/grub.cfg
sudo efibootmgr -v
```

### Mount Points

```bash
findmnt /
findmnt /boot
lsblk -f
```

---

**Installation complete!**

Your base Arch Linux installation should now be configured and ready for further setup.
