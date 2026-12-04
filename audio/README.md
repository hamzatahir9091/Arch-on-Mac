# MacBook Audio Repair — Arch Linux

This is a script I made to fix the audio setup on my **MacBook Pro 2017 (13-inch)** running Arch Linux.

My system specifications:

| Component | Specification |
|---|---|
| Model | MacBook Pro 13-inch (2017) |
| Model Identifier | MacBookPro14,1 |
| Processor | Intel Core i7-7660U |
| RAM | 16 GB |
| Graphics | Intel Iris Plus Graphics 640 |
| Audio | Cirrus Logic CS8409 |

You don't have to panic about dependencies or pre-work. I've included everything for ya (yeah bro, take it).

The setup installs the required audio packages, prepares the kernel headers, and installs the custom CS8409 audio driver using **DKMS**.

There are **two ways** to do this: use the automated script or follow the manual installation steps.

---

## Table of Contents

1. [Using the Script (Recommended)](#1-using-the-script-recommended)
2. [Manual Installation](#2-manual-installation)
3. [Understanding DKMS](#3-understanding-dkms)
4. [After Installation](#4-after-installation)

---

## 1. Using the Script (Recommended)

The easiest way is to let the script handle everything.

### Step 1 — Install curl

Make sure `curl` is installed:

```bash
sudo pacman -S --needed curl
```

### Step 2 — Download the script

```bash
curl -LO https://raw.githubusercontent.com/hamzatahir9091/Arch-on-Mac/main/audio/mac-audio-repair.sh
```

### Step 3 — Make it executable

```bash
chmod +x mac-audio-repair.sh
```

### Step 4 — Run the script

```bash
./mac-audio-repair.sh
```

The script will:

- Check your Arch Linux installation and running kernel.
- Detect and install the matching kernel headers.
- Install missing audio and build dependencies.
- Clone my fork of the CS8409 driver.
- Keep the driver source in a permanent location.
- Install the driver using DKMS.
- Verify the driver installation.
- Rebuild initramfs when `mkinitcpio` is available.

Follow the terminal output and let the installation finish.

**Yessss, that's it!** Reboot your MacBook and check your audio.

---

## 2. Manual Installation

Prefer doing things yourself? No worries. Here's how to set everything up manually.

### Step 1 — Install the required packages

```bash
sudo pacman -S --needed pipewire pipewire-alsa pipewire-pulse wireplumber pavucontrol alsa-utils alsa-tools git base-devel dkms linux-headers
```

These packages provide:

| Package | Purpose |
|---|---|
| pipewire | Audio server |
| pipewire-alsa | ALSA compatibility |
| pipewire-pulse | PulseAudio compatibility |
| wireplumber | Audio session manager |
| pavucontrol | Audio control panel |
| alsa-utils | ALSA utilities |
| alsa-tools | Hardware audio tools |
| git | Clone the driver repository |
| base-devel | Build tools |
| dkms | Automatically rebuild kernel modules |
| linux-headers | Headers needed to build the driver |

**Note:** `linux-headers` is for the standard Arch `linux` kernel. If you're using another kernel, install its matching headers instead.

### Step 2 — Clone the driver repository

I'm maintaining my own fork of David Jo's original repository, so we'll use that instead.

Go to your home directory:

```bash
cd ~
```

Clone the repository:

```bash
git clone https://github.com/hamzatahir9091/snd_hda_macbookpro.git
```

Enter the directory:

```bash
cd snd_hda_macbookpro
```

### Step 3 — Install the CS8409 driver

Run the original installer:

```bash
sudo ./install.cirrus.driver.sh -i
```

That's the important part.

The installer handles the driver preparation, kernel source patches, compilation and DKMS installation.

### Step 4 — Rebuild initramfs

After the driver installation finishes:

```bash
sudo mkinitcpio -P
```

This regenerates the initramfs images for your installed kernels.

### Step 5 — Reboot

```bash
reboot
```

After rebooting, check whether your audio devices are detected and working.

---

## 3. Understanding DKMS

So, what exactly is DKMS?

**DKMS (Dynamic Kernel Module Support)** automatically rebuilds external kernel modules when a new kernel version is installed.

Normally, a custom driver compiled for one kernel version may not work after a kernel update.

DKMS helps solve this problem by rebuilding the driver for the new kernel.

The driver repository already includes its own DKMS configuration:

| File | Purpose |
|---|---|
| `dkms.conf` | Defines how DKMS builds and installs the driver |
| `dkms.sh` | Handles DKMS registration and installation |
| `install.cirrus.driver.sh` | Prepares and installs the CS8409 driver |
| `Makefile` | Defines the build process |

You don't need to manually register the module or write your own DKMS configuration. The driver's installer handles that.

### What happens after a kernel update?

1. Arch installs the new kernel.
2. DKMS detects the new kernel.
3. DKMS rebuilds the CS8409 driver using the matching headers.
4. The driver becomes available for the new kernel.

**Important:** DKMS still needs the matching kernel headers and the driver's source files. Keep the driver source available so future rebuilds can work.

---

## 4. After Installation

Once you've rebooted, you can verify the installation.

### Check the running kernel

```bash
uname -r
```

### Check DKMS status

```bash
dkms status
```

You should see an entry for `snd_hda_macbookpro`.

### Check whether the driver is loaded

```bash
lsmod | grep snd_hda_codec_cs8409
```

### Check audio devices

```bash
wpctl status
```

### Open the audio control panel

```bash
pavucontrol
```

---

## Important Notes

- These instructions are based on my MacBook Pro 2017 (MacBookPro14,1) with the Cirrus Logic CS8409 audio codec.
- The driver is based on David Jo's `snd_hda_macbookpro` project, maintained in my own fork.
- No external firmware downloads are included in this guide.
- Always install matching kernel headers before building the driver.
- If audio breaks after a kernel update, first check DKMS status and whether the driver was successfully rebuilt.
- Other MacBook models may require different hardware-specific configurations.

**Original driver:** https://github.com/davidjo/snd_hda_macbookpro

**My fork:** https://github.com/hamzatahir9091/snd_hda_macbookpro

**My scripts and installation guides:** https://github.com/hamzatahir9091/Arch-on-Mac

---

That's it. Enjoy your working audio, bro!
