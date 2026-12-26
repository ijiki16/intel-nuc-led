#!/bin/bash
# Install nuc_led via DKMS (rebuilt on kernel updates) and load it at boot.
# Usage: sudo ./install-fedora.sh
# The user who runs sudo becomes owner of /proc/acpi/nuc_led, so they can
# control the LEDs without root.
set -euo pipefail

if [ "$(id -u)" -ne 0 ]; then
    echo "Run with sudo: sudo $0" >&2
    exit 1
fi

SRC="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
VER=1.0
LED_UID="${SUDO_UID:-0}"

dnf install -y dkms gcc make "kernel-devel-$(uname -r)"

# Copy source to /usr/src and build for the running kernel
rm -rf "/usr/src/intel-nuc-led-$VER"
mkdir -p "/usr/src/intel-nuc-led-$VER"
cp "$SRC"/{nuc_led.c,Makefile,dkms.conf} "/usr/src/intel-nuc-led-$VER/"
dkms remove -m intel-nuc-led -v "$VER" --all 2>/dev/null || true
dkms install -m intel-nuc-led -v "$VER"

# With Secure Boot on, the kernel only loads the module if DKMS's signing key
# is enrolled in the firmware. Queue it for enrollment on the next reboot.
NEED_REBOOT=0
if mokutil --sb-state 2>/dev/null | grep -q "SecureBoot enabled" &&
   ! mokutil --test-key /var/lib/dkms/mok.pub 2>/dev/null | grep -q "already enrolled"; then
    echo
    echo "Secure Boot is on: enrolling the DKMS signing key."
    echo "Choose a one-time password; you'll type it again in the blue"
    echo "MOK Manager screen after reboot (Enroll MOK -> Continue -> Yes)."
    mokutil --import /var/lib/dkms/mok.pub
    NEED_REBOOT=1
fi

# Load at boot
echo nuc_led > /etc/modules-load.d/nuc_led.conf
echo "options nuc_led nuc_led_uid=$LED_UID" > /etc/modprobe.d/nuc_led.conf

dkms status intel-nuc-led

if [ "$NEED_REBOOT" -eq 1 ]; then
    echo "Done. Reboot and enroll the key; the module then loads automatically."
    exit 0
fi

# Reload so the new build and options take effect now
rmmod nuc_led 2>/dev/null || true
modprobe nuc_led
ls -l /proc/acpi/nuc_led
echo "Done."
