#!/usr/bin/env bash
# Run from the repository root. Generates a review copy only.
set -euC
umask 077

case "${1:-i3}" in
    i3) desktop=i3-wm; driver=intel ;;
    tty) desktop=''; driver='' ;;
    *) echo "Usage: bash $0 [i3|tty] [zen|linux|lts|hardened] [ssd|hdd]" >&2; exit 2 ;;
esac

case "${2:-zen}" in
    zen) kernel=linux-zen; extra=linux-zen ;;
    lts|hardened) kernel=linux-$2; extra=$kernel ;;
    linux) kernel=linux; extra='' ;;
    *) echo "Choose zen, linux, lts or hardened" >&2; exit 2 ;;
esac
case "${3:-ssd}" in
    ssd) trim=true ;;
    hdd) trim=false ;;
    *) echo "Choose ssd or hdd" >&2; exit 2 ;;
esac
grep -q "^SYSTEMD_BOOT_KERNEL=" alis.conf || { echo "Use the updated alis.conf" >&2; exit 1; }
output="alis-i7-10700-${1:-i3}.conf"
sed -E "
    s/^DEVICE=.*/DEVICE=\"\"/
    s/^LOG_TRACE=.*/LOG_TRACE=\"false\"/
    s/^FILE_SYSTEM_TYPE=.*/FILE_SYSTEM_TYPE=\"ext4\"/
    s/^KERNELS=.*/KERNELS=\"$extra\"/
    s/^SYSTEMD_BOOT_KERNEL=.*/SYSTEMD_BOOT_KERNEL=\"$kernel\"/
    s/^DEVICE_TRIM=.*/DEVICE_TRIM=\"$trim\"/
    s/^SWAP_SIZE=.*/SWAP_SIZE=\"8192\"/
    s/^FASTBOOT=.*/FASTBOOT=\"false\"/
    s/^FRAMEBUFFER_COMPRESSION=.*/FRAMEBUFFER_COMPRESSION=\"false\"/
    s/^DISPLAY_DRIVER_HARDWARE_VIDEO_ACCELERATION_INTEL=.*/DISPLAY_DRIVER_HARDWARE_VIDEO_ACCELERATION_INTEL=\"intel-media-driver\"/
    s/^DESKTOP_ENVIRONMENT=.*/DESKTOP_ENVIRONMENT=\"$desktop\"/
    s/^DISPLAY_DRIVER=.*/DISPLAY_DRIVER=\"$driver\"/
    s/^DISPLAY_DRIVER_DDX=.*/DISPLAY_DRIVER_DDX=\"false\"/
    s/^PLYMOUTH=.*/PLYMOUTH=\"false\"/
    s/^PACKAGES_INSTALL=.*/PACKAGES_INSTALL=\"false\"/
    s/^USER_NAME=.*/USER_NAME=\"\"/
    s/^(ROOT|USER)_PASSWORD(_RETYPE)?=.*/\\1_PASSWORD\\2=\"ask\"/
    s/^REBOOT=.*/REBOOT=\"false\"/
" alis.conf > "$output"
echo "Review $output and set DEVICE and USER_NAME before use."
