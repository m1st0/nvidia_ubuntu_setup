#!/usr/bin/env zsh
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: Copyright (c) 2026 Maulik Mistry
#
# gpu_power_state.zsh - Emergency ACPI power control of a hung Nvidia card.
#
# Author: Maulik Mistry
# Please share support: https://www.paypal.com/paypalme/m1st0
#                       https://venmo.com/code?user_id=3319592654995456106&created=1753283702


SCRIPT_DIR="${0:A:h}"
source "$SCRIPT_DIR/vendor/tput_shell_colorize/tput_shell_colorize.sh"

# ACPI path is machine-specific. Override if yours differs.
ACPI_GPU="${ACPI_GPU:-\\_SB_.PCI0.PEG0.PEGP}"

gpu_state() {
  local state="${1:l}" result

  if [[ "$state" != (on|off) ]]; then
    messenger_std "Usage: $0 [on|off]"
    return 1
  fi

  linefeed
  messenger_std "Forcing NVIDIA GPU $state..."

  if ! sudo modprobe acpi_call || [[ ! -e /proc/acpi/call ]]; then
    messenger_std "Error: acpi_call is not available."
    return 1
  fi

  if ! sudo tee /proc/acpi/call <<< "$ACPI_GPU._${state:u}" > /dev/null; then
    messenger_std "Error: Failed to write to /proc/acpi/call."
    return 1
  fi

  result="$(sudo cat /proc/acpi/call | tr -d '\0')"
  if [[ "$result" == Error* ]]; then
    messenger_std "ACPI call failed: $result"
    return 1
  fi

  if [[ "$state" == off ]]; then
    # Backgrounded because removing a hung card can block.
    local dev="/sys/bus/pci/devices/${GPU_DEV:-0000:01:00.0}"
    sudo -v
    sudo sh -c "echo 1 > $dev/remove" &!
  fi

  if [[ "$state" == off ]]; then
    messenger_end "NVIDIA GPU forced off with ACPI _OFF. Save your work and reboot to use it again."
  else
    messenger_end "ACPI _ON sent. This cannot restore a removed GPU. Reboot instead."
  fi
}

gpu_state "$@"
