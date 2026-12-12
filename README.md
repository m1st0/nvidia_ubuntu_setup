<!--
SPDX-License-Identifier: Apache-2.0
SPDX-FileCopyrightText: Copyright (c) 2023-2026 Maulik Mistry
-->
# nvidia_ubuntu_setup

This project sets up and manages NVIDIA GPUs on Ubuntu systems using Wayland, with the [nvdriver](https://github.com/QuixiAI/nvdriver) (`nvidia_rs`) kernel modules.

`nvidia_wake.zsh` loads the modules and launches an application on the discrete NVIDIA GPU.

A separate hardware-level power script, `gpu_power_state.zsh`, is independent of `nvidia_wake.zsh`.

Please share support:

* [PayPal](https://www.paypal.com/paypalme/m1st0)
* [Venmo](https://venmo.com/code?user_id=3319592654995456106&created=1753283702)

Copyright (c) 2023-2026 Maulik Mistry

This project is licensed under the Apache License 2.0. See the [LICENSE.txt](LICENSE.txt) file for details.

## Upgrading from v1.0.0

v2.0.0 is a breaking change:

* `nvidia_wake.zsh` uses `nvidia_rs` instead of the stock NVIDIA kernel modules.
* Files in `modprobe.d/` are named by PCI ID, such as `10de_1c20.conf`.

## Setup

1. Install the NVIDIA userspace packages with `./nvidia_module_install.zsh`.
2. From the nvdriver repository, install its modules:

```sh
BIND_DEV_NODES=0 ./install.sh
```

This relies on udev symlinks for `/dev/nvidia*`. Docker GPU containers may need nvdriver's bind mounts instead.

## Scripts

### nvidia_module_install.zsh

Installs the official NVIDIA userspace packages and stock kernel modules, plus `nvidia-vaapi-driver`. With `nvdriver` (Setup step 2), the userspace packages are still required, but `nvidia_rs` replaces the stock kernel modules.

The script also blacklists automatic loading of the stock modules and masks NVIDIA services that can interfere with the intended Wayland configuration.

The NVIDIA driver version is defined in one place in the script and is used when selecting packages. Only the kernel packages are held, so userspace updates within that version series can still arrive.

Usage:

`./nvidia_module_install.zsh`

### nvidia_wake.zsh

Usage:

```sh
./nvidia_wake.zsh glxinfo
./nvidia_wake.zsh kdenlive
./nvidia_wake.zsh blender
./nvidia_wake.zsh            # No command: unload modules
```

When given a command, the script:

1. Sets the GPU's PCI power control to `on`.
2. Loads `nvidia_rs`, `nvidia_rs_uvm_bridge`, and `nvidia_rs_modeset_bridge`.
3. Applies the default NVIDIA Wayland/PRIME environment.
4. Loads an optional application-specific configuration from `conf.d/`.
5. Runs the application.

The modules stay loaded after the application exits.

The script uses the first NVIDIA display device. To select another:

```sh
GPU_DEV=0000:01:00.0 ./nvidia_wake.zsh blender
```

The default environment is:

* `__NV_PRIME_RENDER_OFFLOAD=1`
* `__GLX_VENDOR_LIBRARY_NAME=nvidia`
* `__VK_LAYER_NV_optimus=NVIDIA_only`
* `VK_DRIVER_FILES=/usr/share/vulkan/icd.d/nvidia_icd.json`
* `GBM_BACKEND=nvidia-drm`
* `GDK_BACKEND=wayland`

#### Application settings

Add `conf.d/<command>.conf`, such as `google-chrome.conf` or `vainfo.conf`. These files can adjust `env_vars` and `app_args`.

#### GPU settings

Add `modprobe.d/<vendor>_<device>.conf`. Find the ID with:

```sh
lspci -n -d 10de:
```

Example `modprobe.d/10de_1c20.conf`:

```ini
# NVIDIA GP106M / GeForce GTX 1060 Mobile
options nvidia_rs runtime_engines=1
```

When a matching file exists, it is passed with `modprobe -C`, so `/etc/modprobe.d/` is ignored for that call. Include every needed option in the local file.

The script sets `pci_target` and `driver_version` automatically. These apply only when `nvidia_rs` is not already loaded. Modules loaded at boot use `/etc/modprobe.d/`.

#### Unloading and power

Running the script without a command unloads the modules and sets PCI power control to `auto` for the GPU and its audio function. Close GPU applications first.

The reported runtime status shows whether the GPU actually suspended.

### nvidia-kernel-common.conf

Retains the NVIDIA package version used by this setup. Later package versions can make extensive changes to Ubuntu's NVIDIA configuration and break functionality.

### gpu_power_state.zsh

Emergency power control for when the NVIDIA GPU hangs the system. For normal use, run `./nvidia_wake.zsh` with no arguments instead.

Usage:

```zsh
./gpu_power_state.zsh off   # Force the GPU off, then reboot
./gpu_power_state.zsh on    # Restore ACPI power only if the GPU was not removed
```

`off` cuts power through ACPI and removes the GPU from the PCI bus. `on` cannot bring back a removed GPU, so reboot to use it again.

Requires the `acpi_call` kernel module. The default ACPI path is machine-specific and can be overridden with `ACPI_GPU`.

## Requirements

* Ubuntu or another Debian-based Linux distribution.
* ZSH.
* `sudo` privileges.
* An NVIDIA GPU supported by `nvdriver`.
* Kernel headers and the Rust toolchain needed to build `nvdriver`.
* A Wayland session.

## Known Limitations

* nvdriver support varies by GPU generation. Check its README for tested hardware.
* The script manages one NVIDIA GPU at a time.
* Hybrid-GPU laptops may need extra configuration for their firmware and power management.
* Busy modules can prevent unloading.
* A mismatch between `driver_version` and the userspace libraries causes NVML errors.
