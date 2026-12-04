
#!/usr/bin/env bash

# MacBook CS8409 Audio Driver Setup
# Target: Arch Linux
# Hardware: MacBookPro14,1 / Cirrus Logic CS8409
#
# Installs audio dependencies and the CS8409 driver using DKMS.
# Driver source: hamzatahir9091/snd_hda_macbookpro
#
# DKMS source is kept permanently under /usr/local/src.
# No external firmware files are downloaded.

set -Eeuo pipefail

# -----------------------------
# Configuration
# -----------------------------

DRIVER_REPO="https://github.com/hamzatahir9091/snd_hda_macbookpro.git"

DRIVER_NAME="snd_hda_macbookpro"
DRIVER_VERSION="0.1"

DRIVER_SOURCE="/usr/local/src/snd_hda_macbookpro"
DKMS_SOURCE="/usr/src/${DRIVER_NAME}-${DRIVER_VERSION}"

DEPENDENCIES=(
    pipewire
    pipewire-alsa
    pipewire-pulse
    wireplumber
    pavucontrol
    alsa-utils
    alsa-tools
    git
    base-devel
    dkms
    curl
    wget
    patch
)

# -----------------------------
# Logging
# -----------------------------

info() {
    printf '\n[INFO] %s\n' "$*"
}

success() {
    printf '\n[OK] %s\n' "$*"
}

warn() {
    printf '\n[WARN] %s\n' "$*" >&2
}

error() {
    printf '\n[ERROR] %s\n' "$*" >&2
    exit 1
}

on_error() {
    local status=$?
    printf '\n[ERROR] Command failed at line %s.\n' "$1" >&2
    printf '[ERROR] Exit status: %s\n' "$status" >&2
    printf '[ERROR] Command: %s\n' "$2" >&2
    exit "$status"
}

trap 'on_error "$LINENO" "$BASH_COMMAND"' ERR

# -----------------------------
# Root check
# -----------------------------

if [[ $EUID -ne 0 ]]; then
    info "Requesting administrator privileges..."

    SCRIPT_PATH="$(readlink -f "$0")"

    exec sudo -E bash "$SCRIPT_PATH" "$@"
fi

# -----------------------------
# System check
# -----------------------------

info "Checking system requirements..."

[[ -f /etc/arch-release ]] \
    || error "This script is intended for Arch Linux."

command -v pacman >/dev/null \
    || error "pacman not found."

command -v git >/dev/null \
    || error "Git not found."

KERNEL="$(uname -r)"

info "Detected kernel: $KERNEL"
info "Target hardware: MacBookPro14,1 / CS8409"

# -----------------------------
# Kernel header detection
# -----------------------------

info "Detecting matching kernel headers..."

MODULE_DIR="/usr/lib/modules/$KERNEL"
PKGBASE_FILE="$MODULE_DIR/pkgbase"

[[ -d "$MODULE_DIR" ]] \
    || error "Kernel module directory not found: $MODULE_DIR"

[[ -f "$PKGBASE_FILE" ]] \
    || error "Cannot identify the package owning kernel $KERNEL.

This may be a custom kernel.
Install its matching headers manually."

KERNEL_PACKAGE="$(<"$PKGBASE_FILE")"
HEADER_PACKAGE="${KERNEL_PACKAGE}-headers"

info "Kernel package: $KERNEL_PACKAGE"
info "Required headers: $HEADER_PACKAGE"

# -----------------------------
# Dependency installation
# -----------------------------

info "Checking required packages..."

PACKAGES=("${DEPENDENCIES[@]}" "$HEADER_PACKAGE")
MISSING=()

for pkg in "${PACKAGES[@]}"; do
    if ! pacman -Q "$pkg" >/dev/null 2>&1; then
        MISSING+=("$pkg")
    fi
done

if ((${#MISSING[@]})); then

    info "The following packages are missing:"

    printf '  - %s\n' "${MISSING[@]}"

    info "Installing missing dependencies..."

    pacman -S --needed --noconfirm "${MISSING[@]}"

    success "Dependencies installed."

else
    success "All required packages are already installed."
fi

# -----------------------------
# Verify kernel headers
# -----------------------------

info "Verifying kernel headers..."

if [[ ! -f "$MODULE_DIR/build/Makefile" ]]; then
    error "Matching headers are unavailable for kernel $KERNEL.

Expected:
$MODULE_DIR/build/Makefile

Your running kernel and installed kernel packages may not match.

Reboot into the installed kernel and run this script again."
fi

success "Matching kernel headers are available."

# -----------------------------
# Prepare permanent source directory
# -----------------------------

info "Preparing permanent driver source directory..."

install -d -m 755 "$(dirname "$DRIVER_SOURCE")"

if [[ -d "$DRIVER_SOURCE/.git" ]]; then

    info "Existing driver repository found."

    cd "$DRIVER_SOURCE"

    CURRENT_REPO="$(git remote get-url origin)"

    if [[ "$CURRENT_REPO" != "$DRIVER_REPO" ]]; then
        error "The existing source directory belongs to another repository.

Expected: $DRIVER_REPO
Found:    $CURRENT_REPO

Move or back up the existing directory before continuing."
    fi

    if [[ -n "$(git status --porcelain)" ]]; then
        error "The driver repository contains local modifications.

Commit or back up your changes before updating it."
    fi

    info "Fetching updates from your GitHub fork..."

    git fetch --prune origin

    git pull --ff-only origin "$(git branch --show-current)"

    success "Driver source updated."

else

    if [[ -e "$DRIVER_SOURCE" ]]; then
        error "The driver source path exists but is not a Git repository:

$DRIVER_SOURCE

Move or back up that directory before continuing."
    fi

    info "Cloning your driver repository..."

    git clone "$DRIVER_REPO" "$DRIVER_SOURCE"

    success "Driver repository cloned."
fi

cd "$DRIVER_SOURCE"

# -----------------------------
# Verify driver files
# -----------------------------

info "Checking required driver files..."

[[ -f install.cirrus.driver.sh ]] \
    || error "Driver installer not found."

[[ -f dkms.sh ]] \
    || error "DKMS installer not found."

[[ -f dkms.conf ]] \
    || error "DKMS configuration not found."

success "Driver and DKMS files are present."

# -----------------------------
# Prepare DKMS source link
# -----------------------------

info "Preparing DKMS source link..."

if [[ -L "$DKMS_SOURCE" ]]; then

    EXISTING_TARGET="$(readlink -f "$DKMS_SOURCE" || true)"

    if [[ "$EXISTING_TARGET" != "$DRIVER_SOURCE" ]]; then
        warn "Existing DKMS source link points elsewhere."
        info "Replacing the incorrect symbolic link..."

        rm "$DKMS_SOURCE"
    fi

elif [[ -e "$DKMS_SOURCE" ]]; then

    error "A real directory already exists at:

$DKMS_SOURCE

Expected a symbolic link to:
$DRIVER_SOURCE

Inspect it before continuing."

fi

if [[ ! -e "$DKMS_SOURCE" ]]; then
    ln -s "$DRIVER_SOURCE" "$DKMS_SOURCE"
fi

success "DKMS source link is ready."

# -----------------------------
# Existing DKMS cleanup
# -----------------------------

info "Checking existing DKMS registration..."

if dkms status -m "$DRIVER_NAME" -v "$DRIVER_VERSION" 2>/dev/null \
    | grep -q .; then

    info "Existing DKMS registration found."

    info "Removing the previous registration before reinstalling..."

    dkms remove \
        -m "$DRIVER_NAME" \
        -v "$DRIVER_VERSION" \
        --all

    success "Previous DKMS registration removed."

else
    success "No previous DKMS registration found."
fi

# -----------------------------
# Install driver using DKMS
# -----------------------------

info "Starting David Jo's CS8409 DKMS installer..."

info "Using your fork:"
info "$DRIVER_REPO"

info "Using persistent source:"
info "$DRIVER_SOURCE"

bash ./install.cirrus.driver.sh --install

success "Driver installation command completed."

# -----------------------------
# Verify DKMS registration
# -----------------------------

info "Checking DKMS status..."

dkms status

if ! dkms status -m "$DRIVER_NAME" -v "$DRIVER_VERSION" 2>/dev/null \
    | grep -q .; then

    error "The driver does not appear in DKMS status."
fi

success "DKMS registration found."

# -----------------------------
# Verify installed kernel module
# -----------------------------

info "Checking compiled CS8409 module..."

if ! modinfo -k "$KERNEL" snd-hda-codec-cs8409 >/dev/null 2>&1; then
    error "The CS8409 module could not be found for kernel $KERNEL."
fi

modinfo -k "$KERNEL" snd-hda-codec-cs8409 \
    | grep -E '^(filename|version|description):'

success "CS8409 kernel module verified."

# -----------------------------
# Rebuild initramfs
# -----------------------------

if command -v mkinitcpio >/dev/null 2>&1; then

    info "Rebuilding initramfs..."

    mkinitcpio -P

    success "Initramfs rebuilt."

else
    warn "mkinitcpio was not found. Skipping initramfs rebuild."
fi

# -----------------------------
# Finished
# -----------------------------

success "MacBook CS8409 audio setup completed!"

echo
echo "=========================================="
echo "              NEXT STEPS"
echo "=========================================="

echo
echo "1. Reboot your MacBook."
echo
echo "2. Check DKMS:"
echo "   dkms status"
echo
echo "3. Check the loaded audio module:"
echo "   lsmod | grep snd_hda_codec_cs8409"
echo
echo "4. Check audio devices:"
echo "   wpctl status"
echo
echo "5. Open the audio control panel:"
echo "   pavucontrol"
echo
echo "Driver source:"
echo "   $DRIVER_SOURCE"
echo
echo "DKMS source:"
echo "   $DKMS_SOURCE"
echo
echo "=========================================="
