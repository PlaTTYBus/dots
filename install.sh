#!/usr/bin/env bash

# CREDITS: Yoinked by Iynaix (https://github.com/iynaix/dotfiles/blob/main/install.sh)
# Changes I made:
# - Enable nix-command, flakes and pipe-operators for the whole script via NIX_CONFIG
# - Check for blkdiscard support and skip if not supported
# - Encrypt the pool only for the desktop and tuxedo hosts
# - Create the media datasets from the flake (custom.zfs.tank), on a second disk for hosts with their own tank pool
# - Export zpool at the end of the script to avoid "device busy" errors when rebooting
# - The cli host (wsl, kali, ...) only installs the cli apps into the nix profile, enables flakes in the user nix.conf,
#   links the nerd font and saves the age key, no disk is touched
# - After nixos-install:
#   1. Read the username from the flake
#   2. Save the pasted sops age key to /home/<username>/.config/sops/age/keys.txt
#   3. Clone the flake into /home/<username>/projects/dots
# See README.md for a step by step description

set -o errexit
set -o nounset
set -o pipefail

flake="github:PlaTTYBus/dots"

# the installer iso has nix-command and flakes disabled and its /etc/nix/nix.conf is read-only,
# so enable them for every nix call of this script (and everything it starts) through the environment
export NIX_CONFIG="extra-experimental-features = nix-command flakes pipe-operators"
# sudo resets the environment, keep NIX_CONFIG for the commands run as root
function sudo() {
    command sudo --preserve-env=NIX_CONFIG "$@"
}

nix_features=(--extra-experimental-features "nix-command flakes pipe-operators" --option tarball-ttl 0)
nix_eval=(nix eval --raw "${nix_features[@]}")

# asks for the sops age key, sets age_key to the key or to an empty string when skipped
function read_age_key() {
    while true; do
        # -s hides the key while typing / pasting
        read -rsp "Paste the age secret key (AGE-SECRET-KEY-1...), leave empty to skip: " age_key
        echo ""
        # strip surrounding whitespace from pasting
        age_key=$(echo "$age_key" | tr -d '[:space:]')

        if [[ -z "$age_key" || "$age_key" =~ ^AGE-SECRET-KEY-1[0-9A-Z]{58}$ ]]; then
            return
        fi

        echo "Invalid age key, it should look like AGE-SECRET-KEY-1 followed by 58 characters. Please try again."
    done
}

# asked first: the cli host only installs into the user profile and never touches a disk
# the other hosts decide about encryption and whether the media datasets get their own disk
echo "Available hosts:"
hosts=("desktop" "tuxedo" "qemu" "cli")
for i in "${!hosts[@]}"; do
    printf "%d) %s\n" $((i + 1)) "${hosts[i]}"
done

while true; do
    echo
    read -rp "Enter the number of the host to install: " selection
    if [[ "$selection" =~ ^[0-9]+$ ]] &&
       (( selection >= 1 && selection <= ${#hosts[@]} )); then
        host="${hosts[$((selection - 1))]}"
        break
    fi
    echo "Invalid selection."
done

# terminal only (wsl, kali, ...): the cli apps of modules/shell go into the nix profile of the current user
if [[ "$host" == "cli" ]]; then
    if ! command -v nix >/dev/null 2>&1; then
        echo "nix is not installed, install it first: https://nixos.org/download"
        exit 1
    fi
    if [[ "$(uname -m)" != "x86_64" ]]; then
        echo "The cli host is only available for x86_64-linux."
        exit 1
    fi

    # nix renamed profile install to profile add
    profile_add=add
    if ! nix profile add --help >/dev/null 2>&1; then
        profile_add=install
    fi

    if nix profile list "${nix_features[@]}" 2>/dev/null | grep -q "packages\.x86_64-linux\.cli"; then
        echo "Upgrading the cli apps in the nix profile"
        nix profile upgrade "${nix_features[@]}" --refresh cli
    else
        echo "Installing the cli apps into the nix profile"
        nix profile "$profile_add" "${nix_features[@]}" "$flake#cli"
    fi

    # nix of other distros ships without flakes, so plain nix commands (profile upgrade, nix shell, ...) work
    # after the install, extra- keeps the features an installer already enabled (e.g. flakes by determinate)
    echo ""
    nix_conf="${XDG_CONFIG_HOME:-$HOME/.config}/nix/nix.conf"
    features="extra-experimental-features = nix-command flakes pipe-operators"
    mkdir -p "$(dirname "$nix_conf")"
    if grep -qxF "$features" "$nix_conf" 2>/dev/null; then
        echo "The experimental features are already enabled in $nix_conf"
    else
        echo "$features" >> "$nix_conf"
        echo "Enabled the experimental features in $nix_conf"
    fi

    # fontconfig of other distros never looks into the nix profile, the terminal needs the nerd font for starship
    # the link follows the profile, so upgrades of the font need no new link
    echo ""
    echo "Linking the nerd font of the nix profile"
    nix_profile="$HOME/.nix-profile"
    if [[ ! -e "$nix_profile" ]]; then
        # nix with use-xdg-base-directories
        nix_profile="${XDG_STATE_HOME:-$HOME/.local/state}/nix/profile"
    fi
    fonts_dir="${XDG_DATA_HOME:-$HOME/.local/share}/fonts"
    mkdir -p "$fonts_dir"
    ln -sfn "$nix_profile/share/fonts" "$fonts_dir/nix-profile"
    if command -v fc-cache >/dev/null 2>&1; then
        fc-cache -f "$fonts_dir"
    else
        echo "fc-cache not found, the font is picked up after the next login."
    fi
    echo "Set the terminal font to \"JetBrainsMono Nerd Font\" (other fonts fall back to it for the symbols)."

    # same path as sops-nix on NixOS, gh decrypts its token with it (modules/shell/github.nix) and sops uses it by default
    echo ""
    echo "Setting up the sops age key"
    age_keyfile="${XDG_CONFIG_HOME:-$HOME/.config}/sops/age/keys.txt"
    read_age_key
    if [[ -z "$age_key" ]]; then
        echo "No age key saved, copy it to $age_keyfile to use sops."
    elif [[ -f "$age_keyfile" ]] && grep -qxFf <(printf '%s\n' "$age_key") "$age_keyfile"; then
        echo "The age key is already in $age_keyfile"
    else
        # umask so the key is never readable by others, not even briefly
        # appended, so other keys already in the file are kept
        (umask 077 && mkdir -p "$(dirname "$age_keyfile")" && printf '%s\n' "$age_key" >> "$age_keyfile")
        chmod 600 "$age_keyfile"
        echo "Saved age key to $age_keyfile"
    fi
    unset age_key

    echo ""
    echo "Installation complete, only the nix profile, nix.conf, the font link and the age key were changed."
    echo "Start the shell with: fish"
    exit 0
fi

function yesno() {
    local prompt="$1"

    while true; do
        read -rp "$prompt [y/n] " yn
        case $yn in
            [Yy]* ) echo "y"; return;;
            [Nn]* ) echo "n"; return;;
            * ) echo "Please answer yes or no.";;
        esac
    done
}

# nvme partitions have a "p" between disk and number
function part() {
    if [[ "$1" =~ "nvme" ]]; then
        echo "${1}p$2"
    else
        echo "${1}$2"
    fi
}

# prints the selected disk, the optional second argument is left out of the list
function select_disk() {
    local prompt="$1"
    local exclude="${2:-}"
    local disks=()
    local line selection

    while read -r line; do
        [[ "/dev/${line%% *}" == "$exclude" ]] || disks+=("$line")
    done < <(lsblk -ndo NAME,SIZE,MODEL)

    echo -e "\nAvailable disks:\n" >&2
    for i in "${!disks[@]}"; do
        printf "%d) %s\n" $((i+1)) "${disks[i]}" >&2
    done

    while true; do
        echo "" >&2
        read -rp "$prompt: " selection
        if [[ "$selection" =~ ^[0-9]+$ ]] && [ "$selection" -ge 1 ] && [ "$selection" -le ${#disks[@]} ]; then
            break
        fi
        echo "Invalid selection. Please try again." >&2
    done

    echo "/dev/$(echo "${disks[$selection-1]}" | awk '{print $1}')"
}

function wipe_disk() {
    local disk="$1"

    DISCARD_MAX=$(cat "/sys/block/$(basename "$disk")/queue/discard_max_bytes")
    if [ "$DISCARD_MAX" -gt 0 ]; then
        echo "Discard supported on $disk. Running blkdiscard..."
        sudo blkdiscard -f "$disk"
    else
        echo "Discard not supported on $disk. Skipping blkdiscard."
    fi

    sudo sgdisk --clear "$disk"
}

case "$host" in
    desktop|tuxedo)
        echo "Encryption enabled for $host"
        encryption_options=(-O encryption=aes-256-gcm -O keyformat=passphrase -O keylocation=prompt)
        ;;
    *)
        echo "Encryption disabled for $host"
        encryption_options=()
        ;;
esac

echo "Reading the tank pool of $host from the flake"
tank_pool=$("${nix_eval[@]}" "$flake#nixosConfigurations.$host.config.custom.zfs.tank.pool")
echo "Tank pool: $tank_pool"

# in a vm, special case
if [[ -b "/dev/vda" ]]; then
    DISK="/dev/vda"
else
    # listing with the standard lsblk to help with viewing partitions
    lsblk
    DISK=$(select_disk "Enter the number of the disk to install to")
fi

BOOTDISK=$(part "$DISK" 3)
SWAPDISK=$(part "$DISK" 2)
ZFSDISK=$(part "$DISK" 1)

echo "Boot Partition: $BOOTDISK"
echo "SWAP Partition: $SWAPDISK"
echo "ZFS Partition: $ZFSDISK"

# any other pool than zroot lives on its own disk
if [[ "$tank_pool" != "zroot" ]]; then
    TANKDISK=$(select_disk "Enter the number of the disk for the $tank_pool pool" "$DISK")
    TANKZFSDISK=$(part "$TANKDISK" 1)
    echo "$tank_pool Partition: $TANKZFSDISK"
fi

echo ""
do_format=$(yesno "This irreversibly formats $DISK${TANKDISK:+ and $TANKDISK}. Are you sure?")
if [[ $do_format == "n" ]]; then
    exit
fi

echo "Creating partitions"

wipe_disk "$DISK"
sudo sgdisk -n3:1M:+1G -t3:EF00 "$DISK"
sudo sgdisk -n2:0:+16G -t2:8200 "$DISK"
sudo sgdisk -n1:0:0 -t1:BF01 "$DISK"

if [[ -n "${TANKDISK:-}" ]]; then
    wipe_disk "$TANKDISK"
    sudo sgdisk -n1:0:0 -t1:BF01 "$TANKDISK"
fi

# notify kernel of partition changes
sudo sgdisk -p "$DISK" > /dev/null
sleep 5

echo "Creating Swap"
sudo mkswap "$SWAPDISK" --label "SWAP"
sudo swapon "$SWAPDISK"

echo "Creating Boot Disk"
sudo mkfs.fat -F 32 "$BOOTDISK" -n NIXBOOT

pool_options=(
    -o ashift=12
    -o autotrim=on
    -O compression=zstd
    -O acltype=posixacl
    -O atime=off
    -O xattr=sa
    -O normalization=formD
    -O mountpoint=none
)

echo "Creating base zpool"
sudo zpool create -f "${pool_options[@]}" "${encryption_options[@]}" zroot "$ZFSDISK"

# NOTE: legacy mounts are used so they can be managed by fstab and swapped out via nixos configuration, e.g. for tmpfs
echo "Creating /"
sudo zfs create -o mountpoint=legacy zroot/root
sudo zfs snapshot zroot/root@blank
sudo mount -t zfs zroot/root /mnt

# create the boot partition after creating root
echo "Mounting /boot (efi)"
sudo mount --mkdir "$BOOTDISK" /mnt/boot

echo "Creating /nix"
sudo zfs create -o mountpoint=legacy zroot/nix
sudo mount --mkdir -t zfs zroot/nix /mnt/nix

echo "Creating /cache"
sudo zfs create -o mountpoint=legacy zroot/cache
sudo mount --mkdir -t zfs zroot/cache /mnt/cache

echo "Creating /home"
sudo zfs create -o mountpoint=legacy zroot/home
sudo mount --mkdir -t zfs zroot/home /mnt/home

if [[ "$tank_pool" != "zroot" ]]; then
    echo "Creating the $tank_pool pool"
    tank_options=()
    if [[ ${#encryption_options[@]} -gt 0 ]]; then
        # a key file on the encrypted zroot unlocks the pool at boot, so there is only one passphrase
        key="/etc/zfs/keys/$tank_pool.key"
        sudo install -d -m 700 /mnt/etc/zfs/keys
        sudo dd if=/dev/urandom of="/mnt$key" bs=32 count=1 status=none
        sudo chmod 400 "/mnt$key"
        tank_options=(-O encryption=aes-256-gcm -O keyformat=raw -O keylocation="file:///mnt$key")
    fi
    sudo zpool create -f "${pool_options[@]}" "${tank_options[@]}" "$tank_pool" "$TANKZFSDISK"
    if [[ -n "${key:-}" ]]; then
        # the key is only below /mnt during the install
        sudo zfs set keylocation="file://$key" "$tank_pool"
    fi
fi

# the datasets are mounted into the home directory on boot, see modules/zfs.nix
echo "Creating the tank datasets"
tank_script=$("${nix_eval[@]}" "$flake#nixosConfigurations.$host.config.custom.zfs.tank.createScript")
sudo bash -euo pipefail -c "$tank_script"

echo "Installing NixOS..."
sudo nixos-install --no-root-password --option extra-experimental-features "pipe-operators" --flake "$flake#$host" --option tarball-ttl 0
# sudo nixos-install --no-root-password --option extra-experimental-features "pipe-operators" --flake "/mnt/home/pviel/projects/dots#qemu" --option tarball-ttl 0

# sops-nix needs the age key on first boot to decrypt the user passwords, otherwise no user can log in
echo ""
echo "Setting up the sops age key"

# read the username from the specialArgs set in flake.nix, the flake is already fetched by nixos-install
if ! user=$("${nix_eval[@]}" "$flake#nixosConfigurations.$host._module.specialArgs.user"); then
    read -rp "Could not read the username from the flake, please enter it: " user
fi
echo "Using user: $user"

age_dir="/mnt/home/$user/.config/sops/age"
age_keyfile="$age_dir/keys.txt"

# owner as created by nixos-install, fall back to the defaults for the first normal user
uid=$(awk -F: -v u="$user" '$1 == u { print $3 }' /mnt/etc/passwd 2>/dev/null)
gid=$(awk -F: -v u="$user" '$1 == u { print $4 }' /mnt/etc/passwd 2>/dev/null)
uid=${uid:-1000}
gid=${gid:-100}

read_age_key
if [[ -z "$age_key" ]]; then
    echo "WARNING: no age key saved, secrets (including user passwords) will fail to decrypt on boot."
    echo "Copy the key to $age_keyfile before rebooting."
else
    # the home directory does not exist yet before first boot, so create the whole tree with the user as owner
    for dir in "/mnt/home/$user" "/mnt/home/$user/.config" "/mnt/home/$user/.config/sops" "$age_dir"; do
        sudo install -d -m 700 -o "$uid" -g "$gid" "$dir"
    done
    # umask so the key is never readable by others, not even briefly
    (umask 077 && printf '%s\n' "$age_key" | sudo tee "$age_keyfile" > /dev/null)
    sudo chown "$uid:$gid" "$age_keyfile"
    sudo chmod 600 "$age_keyfile"
    echo "Saved age key to $age_keyfile"
fi
unset age_key

# clone the flake so it is ready at ~/projects/dots (/etc/nixos and nh point there)
echo ""
dots_dir="/mnt/home/$user/projects/dots"
if [[ -e "$dots_dir" ]]; then
    echo "$dots_dir already exists, skipping clone"
else
    echo "Cloning flake to $dots_dir"
    sudo install -d -m 700 -o "$uid" -g "$gid" "/mnt/home/$user"
    sudo install -d -m 755 -o "$uid" -g "$gid" "/mnt/home/$user/projects"
    # fall back to git from nixpkgs in case the iso does not ship it
    git_cmd=(git)
    if ! command -v git >/dev/null 2>&1; then
        git_cmd=(nix shell --extra-experimental-features "nix-command flakes" nixpkgs#git -c git)
    fi
    # clone over https, pushing after boot authenticates with the github token from sops (see github.nix)
    sudo "${git_cmd[@]}" clone https://github.com/PlaTTYBus/dots "$dots_dir"
    sudo chown -R "$uid:$gid" "$dots_dir"
fi

echo ""
echo "Installation complete. It is safe to reboot now."
sudo umount -R /mnt
sudo zpool export zroot
if [[ "$tank_pool" != "zroot" ]]; then
    sudo zpool export "$tank_pool"
fi