#!/usr/bin/env bash
set -euo pipefail

if ! rpm -q lm_sensors &> /dev/null; then
  sudo dnf install -y lm_sensors
fi

# Per-board files in ~/.local/share/sensors/, named after the DMI board name
# with spaces as underscores: <board>.lm_sensors and <board>.conf.
sensors_dir="$HOME/.local/share/sensors"
board=$(sed -e 's/[[:space:]]*$//' -e 's/[[:space:]]\+/_/g' /sys/class/dmi/id/board_name)

lm_sensors="$sensors_dir/$board.lm_sensors"
if [ -f "$lm_sensors" ]; then
  sudo install -m 0644 "$lm_sensors" /etc/sysconfig/lm_sensors
  echo "Installed hwmon modules for $board"
fi

conf="$sensors_dir/$board.conf"
if [ -f "$conf" ]; then
  sudo install -m 0644 "$conf" "/etc/sensors.d/$board.conf"
  echo "Installed sensors config for $board"
fi

# Loads the modules and applies the conf's set statements
if [ -f "$lm_sensors" ] || [ -f "$conf" ]; then
  sudo systemctl enable lm_sensors.service
  sudo systemctl restart lm_sensors.service
fi

# Hint when ACPI keeps drivers out of its I/O ranges, as on mj.
# No grep -q: journalctl would die of SIGPIPE and fail the pipeline.
if ! grep -qw acpi_enforce_resources=lax /proc/cmdline &&
   sudo journalctl -k -b --no-pager | grep "conflicts with OpRegion" > /dev/null; then
  echo "ACPI claims I/O ranges that drivers wanted. If a sensor driver failed to"
  echo "load, boot with acpi_enforce_resources=lax."
fi
