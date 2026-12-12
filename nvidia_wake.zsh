#!/usr/bin/env zsh
# SPDX-License-Identifier: Apache-2.0
# SPDX-FileCopyrightText: Copyright (c) 2023-2026 Maulik Mistry
#
# nvidia_wake.zsh - Simplified Nvidia card management
# on Ubuntu 26.04+ using the nvdriver (nvidia_rs) kernel modules.
#
# Author: Maulik Mistry
# Please share support: https://www.paypal.com/paypalme/m1st0
#                       https://venmo.com/code?user_id=3319592654995456106&created=1753283702


SCRIPT_DIR="${0:A:h}"
source "$SCRIPT_DIR/vendor/tput_shell_colorize/tput_shell_colorize.sh"
CONF_DIR="$SCRIPT_DIR/conf.d"
MODPROBE_DIR="$SCRIPT_DIR/modprobe.d"

# First NVIDIA display device. Override with GPU_DEV=0000:xx:00.0
export GPU_DEV="${GPU_DEV:-$(lspci -Dn -d 10de: | awk '$2 ~ /^03/ {print $1; exit}')}"
if [[ -z "$GPU_DEV" ]]; then
  print -u2 "No NVIDIA GPU found."
  exit 1
fi
GPU_SYSFS="/sys/bus/pci/devices/$GPU_DEV"

# Load order. Unloading uses the reverse.
NV_MODULES=(nvidia_rs nvidia_rs_uvm_bridge nvidia_rs_modeset_bridge)
NV_LIB="/usr/lib/x86_64-linux-gnu/libnvidia-ml.so.1"

set_power() {
  printf '%s' "$1" | sudo tee "$GPU_SYSFS/power/control" > /dev/null
}

load_modules() {
  local lib="${NV_LIB:A}" module
  if [[ ! -f "$lib" ]]; then
    messenger_end "NVIDIA userspace library not found: $NV_LIB"
    return 1
  fi

  # Optional per-card config, named by PCI ID, such as 10de_1c20.conf.
  local gpu_id="$(lspci -n -s "$GPU_DEV" | awk '{print $3}')"
  local conf="$MODPROBE_DIR/${gpu_id/:/_}.conf"
  local -a opts=()
  if [[ -f "$conf" ]]; then
    opts=(-C "$conf")
    messenger_std "Using $conf"
  fi

  # Machine-specific values. These override the same options in the file.
  # They apply only when nvidia_rs is not already loaded.
  local -a params=(
    "pci_target=$GPU_DEV"
    "driver_version=${lib##*.so.}"
  )

  for module in "${NV_MODULES[@]}"; do
    if ! sudo modprobe "${opts[@]}" "$module" "${params[@]}"; then
      messenger_end "Failed to load $module."
      return 1
    fi
    params=()  # Only nvidia_rs takes these.
  done

  # Wait for udev to create the /dev/nvidia* links.
  sudo udevadm settle --timeout=5
}

remove_modules() {
  local module
  for module in "${(Oa)NV_MODULES[@]}"; do
    if ! sudo modprobe -r --wait 3000 "$module"; then
      messenger_end "Failed to unload $module."
      return 1
    fi
  done
}

deactivate_gpu() {
  linefeed
  messenger_std "Turning off NVIDIA GPU..."

  remove_modules || return 1
  set_power auto

  # HDMI audio function on the same card.
  local audio_power="/sys/bus/pci/devices/${GPU_DEV%.*}.1/power/control"
  if [[ -e "$audio_power" ]]; then
    printf '%s' auto | sudo tee "$audio_power" > /dev/null
  fi

  linefeed
  messenger_end "PCI power control: $(<$GPU_SYSFS/power/control)"
  messenger_end "PCI runtime status: $(<$GPU_SYSFS/power/runtime_status)"
}

activate_gpu() {
  linefeed
  messenger_std "Turning on NVIDIA GPU..."

  set_power on
  load_modules || return 1

  # Run the specified command on NVIDIA GPU
  linefeed
  messenger_std "Running on NVIDIA GPU: $*"

  # Default
  local -a env_vars=(
    __NV_PRIME_RENDER_OFFLOAD=1
    __GLX_VENDOR_LIBRARY_NAME=nvidia
    __VK_LAYER_NV_optimus=NVIDIA_only
    VK_DRIVER_FILES=/usr/share/vulkan/icd.d/nvidia_icd.json
    GBM_BACKEND=nvidia-drm
    GDK_BACKEND=wayland
  )

  local command_name="$1"
  local app_conf="$CONF_DIR/${command_name:t}.conf"
  local -a app_args=()
  shift

  if [[ -f "$app_conf" ]]; then
    source "$app_conf"
  fi

  env "${env_vars[@]}" "$command_name" "${app_args[@]}" "$@"
}

if [[ -z "$1" ]]; then
  # If no command is provided, deactivate the GPU.
  deactivate_gpu
else
  activate_gpu "$@"
fi
