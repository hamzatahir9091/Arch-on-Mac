#!/usr/bin/env bash
# Personal step-by-step Arch Linux installer for this MacBook.
# Run as root from the Arch ISO after connecting Wi-Fi and partitioning manually.

set -Eeuo pipefail

ROOT_PART=/dev/nvme0n1p3
EFI_PART=/dev/nvme0n1p1
MNT=/mnt
CURRENT_STEP='startup'

# ---- Terminal colors ----
if [[ -t 1 ]]; then
    RED=$'\033[1;31m'; GREEN=$'\033[1;32m'; YELLOW=$'\033[1;33m'
    BLUE=$'\033[1;34m'; CYAN=$'\033[1;36m'; MAGENTA=$'\033[1;35m'
    BOLD=$'\033[1m'; DIM=$'\033[2m'; RESET=$'\033[0m'
else
    RED=''; GREEN=''; YELLOW=''; BLUE=''; CYAN=''; MAGENTA=''
    BOLD=''; DIM=''; RESET=''
fi

print_error() {
    printf '\n%b✖ ERROR%b %s\n' "$RED" "$RESET" "$*" >&2
}

# Usage: run_step DESCRIPTION DISPLAYED_COMMAND RESULT_COMMAND COMMAND [ARG...]
# RESULT_COMMAND is a fixed, script-authored command used to show what changed.
run_step() {
    local description="$1" command_text="$2" result_command="$3"
    shift 3
    CURRENT_STEP="$description"

    printf '\n\n%b━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━%b\n' "$BLUE" "$RESET"
    printf '%bSTEP%b  %s\n' "$MAGENTA" "$RESET" "$description"
    printf '%bCOMMAND%b\n  %b%s%b\n' "$CYAN" "$RESET" "$YELLOW" "$command_text" "$RESET"
    printf '%b━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━%b\n' "$BLUE" "$RESET"
    read -r -p "${BOLD}Press Enter to execute (Ctrl+C to cancel)...${RESET}" _

    if "$@"; then
        if [[ -n "$result_command" ]]; then
            printf '%bRESULT%b\n' "$CYAN" "$RESET"
            if ! eval "$result_command"; then
                print_error "The command ran, but its result check failed: $description"
                exit 1
            fi
        fi
        printf '\n%b✔ SUCCESS%b  %s\n' "$GREEN" "$RESET" "$description"
        printf '\n%b──────────────────────────────────────────────────────────────%b\n' "$DIM" "$RESET"
    else
        local status=$?
        print_error "$description failed (exit code $status). Stopping here."
        exit "$status"
    fi
}

# ---- Safety checks ----
[[ $EUID -eq 0 ]] || { print_error 'Run this script as root from the Arch ISO.'; exit 1; }
[[ -d /sys/firmware/efi/efivars ]] || { print_error 'Boot the Arch ISO in UEFI mode.'; exit 1; }
[[ -b "$ROOT_PART" ]] || { print_error "Root partition not found: $ROOT_PART"; exit 1; }
[[ -b "$EFI_PART" ]] || { print_error "EFI partition not found: $EFI_PART"; exit 1; }

printf '\n%b%sARCH MACBOOK — STEP-BY-STEP INSTALLER (V2)%s%b\n' "$BOLD" "$CYAN" "$RESET" "$RESET"
printf '%bINFO%b Wi-Fi connection and partitioning must already be completed manually.\n' "$BLUE" "$RESET"
printf '%bROOT%b  %s  %b(WILL BE FORMATTED)%b\n' "$YELLOW" "$RESET" "$ROOT_PART" "$RED" "$RESET"
printf '%bEFI%b   %s  %b(mount only; not formatted)%b\n' "$YELLOW" "$RESET" "$EFI_PART" "$GREEN" "$RESET"
printf '%bWARNING%b Running this installer formats the root partition. Do not rerun it on an installation you want to keep.\n' "$RED" "$RESET"

printf '\n%bDESTRUCTIVE ACTION CONFIRMATION%b\n' "$RED" "$RESET"
read -r -p "Type exactly 'FORMAT ROOT' to format $ROOT_PART: " answer
[[ "$answer" == 'FORMAT ROOT' ]] || { printf '%bCancelled. Nothing was formatted.%b\n' "$YELLOW" "$RESET"; exit 1; }

# ---- Mounting and base installation ----
run_step 'Format ROOT (p3)' \
    "mkfs.ext4 $ROOT_PART" \
    "blkid $ROOT_PART" \
    mkfs.ext4 "$ROOT_PART"

run_step 'Mount ROOT' \
    "mount $ROOT_PART /mnt" \
    'findmnt --target /mnt' \
    mount "$ROOT_PART" "$MNT"

run_step 'Create EFI mount point' \
    'mkdir -p /mnt/boot' \
    'ls -ld /mnt/boot' \
    mkdir -p "$MNT/boot"

run_step 'Mount EFI (p1)' \
    "mount $EFI_PART /mnt/boot" \
    'findmnt --target /mnt/boot' \
    mount "$EFI_PART" "$MNT/boot"

run_step 'Install base Arch Linux packages' \
    'pacstrap /mnt base linux linux-firmware nano sudo networkmanager grub efibootmgr' \
    'pacman --root /mnt -Q base linux linux-firmware nano sudo networkmanager grub efibootmgr' \
    pacstrap "$MNT" base linux linux-firmware nano sudo networkmanager grub efibootmgr

run_step 'Generate fstab' \
    'genfstab -U /mnt > /mnt/etc/fstab' \
    'cat /mnt/etc/fstab' \
    bash -c 'genfstab -U /mnt > /mnt/etc/fstab'

# ---- Ask for configurable identity ----
printf '\n%bSYSTEM IDENTITY%b\n' "$MAGENTA" "$RESET"
read -r -p 'Hostname [archmac]: ' HOSTNAME
HOSTNAME=${HOSTNAME:-archmac}
[[ "$HOSTNAME" =~ ^[a-zA-Z0-9]([a-zA-Z0-9-]*[a-zA-Z0-9])?$ ]] || { print_error 'Invalid hostname.'; exit 1; }
read -r -p 'Username [ha]: ' USERNAME
USERNAME=${USERNAME:-ha}
[[ "$USERNAME" =~ ^[a-z_][a-z0-9_-]*\$?$ ]] || { print_error 'Invalid username.'; exit 1; }

# ---- Build the command-by-command chroot sequence ----
cat > "$MNT/root/.archmac-chroot-steps.sh" <<'CHROOT_SCRIPT'
#!/usr/bin/env bash
set -Eeuo pipefail

if [[ -t 1 ]]; then
    RED=$'\033[1;31m'; GREEN=$'\033[1;32m'; YELLOW=$'\033[1;33m'
    BLUE=$'\033[1;34m'; CYAN=$'\033[1;36m'; MAGENTA=$'\033[1;35m'
    BOLD=$'\033[1m'; DIM=$'\033[2m'; RESET=$'\033[0m'
else
    RED=''; GREEN=''; YELLOW=''; BLUE=''; CYAN=''; MAGENTA=''
    BOLD=''; DIM=''; RESET=''
fi

run_step() {
    local description="$1" command_text="$2" result_command="$3"
    shift 3
    printf '\n\n%b━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━%b\n' "$BLUE" "$RESET"
    printf '%bSTEP%b  %s\n' "$MAGENTA" "$RESET" "$description"
    printf '%bCOMMAND%b\n  %b%s%b\n' "$CYAN" "$RESET" "$YELLOW" "$command_text" "$RESET"
    printf '%b━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━%b\n' "$BLUE" "$RESET"
    read -r -p "${BOLD}Press Enter to execute (Ctrl+C to cancel)...${RESET}" _

    if "$@"; then
        if [[ -n "$result_command" ]]; then
            printf '%bRESULT%b\n' "$CYAN" "$RESET"
            if ! eval "$result_command"; then
                printf '\n%b✖ ERROR%b Result check failed: %s\n' "$RED" "$RESET" "$description" >&2
                exit 1
            fi
        fi
        printf '\n%b✔ SUCCESS%b  %s\n' "$GREEN" "$RESET" "$description"
        printf '\n%b──────────────────────────────────────────────────────────────%b\n' "$DIM" "$RESET"
    else
        local status=$?
        printf '\n%b✖ ERROR%b %s failed (exit code %s). Stopping here.\n' "$RED" "$RESET" "$description" "$status" >&2
        exit "$status"
    fi
}

HOSTNAME_VALUE="$INSTALL_HOSTNAME"
USERNAME_VALUE="$INSTALL_USERNAME"

run_step 'Set timezone' \
    'ln -sf /usr/share/zoneinfo/Asia/Karachi /etc/localtime' \
    'readlink -f /etc/localtime' \
    ln -sf /usr/share/zoneinfo/Asia/Karachi /etc/localtime

run_step 'Synchronize hardware clock' \
    'hwclock --systohc' \
    'hwclock --show' \
    hwclock --systohc

run_step 'Enable en_US.UTF-8 locale in /etc/locale.gen' \
    'awk: uncomment or normalize the en_US.UTF-8 UTF-8 entry in /etc/locale.gen' \
    'grep -n "^en_US[.]UTF-8 UTF-8$" /etc/locale.gen' \
    bash -c '
        set -e
        file=/etc/locale.gen
        tmp=$(mktemp /etc/locale.gen.XXXXXX)
        if ! awk '\''
            BEGIN { found = 0 }
            /^[[:space:]]*#?[[:space:]]*en_US[.]UTF-8[[:space:]]+UTF-8([[:space:]]|$)/ {
                if (!found) print "en_US.UTF-8 UTF-8"
                found = 1
                next
            }
            { print }
            END { if (!found) exit 1 }
        '\'' "$file" > "$tmp"; then
            rm -f "$tmp"
            echo "Could not find an en_US.UTF-8 UTF-8 entry in /etc/locale.gen" >&2
            exit 1
        fi
        cat "$tmp" > "$file"
        rm -f "$tmp"
        grep -Fxq "en_US.UTF-8 UTF-8" "$file"
    '

run_step 'Generate locale' \
    'locale-gen' \
    'locale -a | grep -i "^en_US[.]utf8$"' \
    locale-gen

run_step 'Set system locale' \
    'printf LANG=en_US.UTF-8 to /etc/locale.conf' \
    'cat /etc/locale.conf' \
    bash -c 'printf "LANG=en_US.UTF-8\\n" > /etc/locale.conf'

run_step 'Configure console keyboard' \
    'printf KEYMAP=us to /etc/vconsole.conf' \
    'cat /etc/vconsole.conf' \
    bash -c 'printf "KEYMAP=us\\n" > /etc/vconsole.conf'

run_step 'Set hostname' \
    "write $HOSTNAME_VALUE to /etc/hostname" \
    'cat /etc/hostname' \
    bash -c 'printf "%s\\n" "$1" > /etc/hostname' _ "$HOSTNAME_VALUE"

run_step 'Configure /etc/hosts' \
    "write localhost and $HOSTNAME_VALUE.localdomain entries to /etc/hosts" \
    'cat /etc/hosts' \
    bash -c 'printf "127.0.0.1   localhost\\n::1         localhost\\n127.0.1.1   %s.localdomain %s\\n" "$1" "$1" > /etc/hosts' _ "$HOSTNAME_VALUE"

run_step 'Set root password (password input is hidden)' \
    'passwd' \
    'passwd -S root' \
    passwd

run_step 'Install GRUB for UEFI' \
    'grub-install --target=x86_64-efi --efi-directory=/boot --bootloader-id=GRUB' \
    'find /boot/EFI -maxdepth 2 -type f -iname "*.efi" -print' \
    grub-install --target=x86_64-efi --efi-directory=/boot --bootloader-id=GRUB

run_step 'Generate GRUB configuration' \
    'grub-mkconfig -o /boot/grub/grub.cfg' \
    'ls -lh /boot/grub/grub.cfg' \
    grub-mkconfig -o /boot/grub/grub.cfg

run_step 'Create regular user' \
    "useradd -m -G wheel -s /bin/bash $USERNAME_VALUE" \
    "id $USERNAME_VALUE" \
    useradd -m -G wheel -s /bin/bash "$USERNAME_VALUE"

run_step "Set password for $USERNAME_VALUE (password input is hidden)" \
    "passwd $USERNAME_VALUE" \
    "passwd -S $USERNAME_VALUE" \
    passwd "$USERNAME_VALUE"

run_step 'Enable NetworkManager' \
    'systemctl enable NetworkManager' \
    'systemctl is-enabled NetworkManager' \
    systemctl enable NetworkManager

run_step 'Enable sudo access for wheel group' \
    'uncomment the %wheel rule in /etc/sudoers' \
    'grep -n "^[[:space:]]*%wheel[[:space:]]\+ALL=(ALL:ALL)[[:space:]]\+ALL$" /etc/sudoers' \
    bash -c '
        set -e
        file=/etc/sudoers
        tmp=$(mktemp /etc/sudoers.XXXXXX)
        awk '\''
            /^[[:space:]]*#[[:space:]]*%wheel[[:space:]]+ALL=\(ALL:ALL\)[[:space:]]+ALL[[:space:]]*$/ {
                sub(/^[[:space:]]*#[[:space:]]*/, "")
            }
            { print }
        '\'' "$file" > "$tmp"
        chmod 440 "$tmp"
        visudo -c -f "$tmp"
        chown root:root "$tmp"
        mv "$tmp" "$file"
        visudo -c
    '

run_step 'Validate sudoers configuration' \
    'visudo -c' \
    'visudo -c' \
    visudo -c

printf '\n%b✔ SUCCESS%b All chroot configuration steps completed.\n' "$GREEN" "$RESET"
CHROOT_SCRIPT
chmod 700 "$MNT/root/.archmac-chroot-steps.sh"

run_step 'Run configuration steps inside chroot' \
    'arch-chroot /mnt /usr/bin/env INSTALL_HOSTNAME=... INSTALL_USERNAME=... /bin/bash /root/.archmac-chroot-steps.sh' \
    "printf '%s\\n' 'Chroot helper exited successfully.'" \
    arch-chroot "$MNT" /usr/bin/env \
        INSTALL_HOSTNAME="$HOSTNAME" INSTALL_USERNAME="$USERNAME" \
        /bin/bash /root/.archmac-chroot-steps.sh

run_step 'Remove temporary chroot helper' \
    'rm -f /mnt/root/.archmac-chroot-steps.sh' \
    'test ! -e /mnt/root/.archmac-chroot-steps.sh && echo "Temporary helper removed."' \
    rm -f "$MNT/root/.archmac-chroot-steps.sh"

run_step 'Unmount installation' \
    'umount -R /mnt' \
    'if findmnt -rn -R /mnt; then printf "ERROR: mounts remain under /mnt\\n" >&2; exit 1; else printf "No mounted filesystems remain under /mnt.\\n"; fi' \
    umount -R "$MNT"

printf '\n%b%sINSTALLATION COMMANDS COMPLETED%s%b\n' "$BOLD" "$GREEN" "$RESET" "$RESET"
printf '%bINFO%b Review the output. You can now reboot manually.\n' "$BLUE" "$RESET"
run_step 'Reboot' 'reboot' 'Reboot command accepted.' reboot
