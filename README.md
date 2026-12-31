# Mobile NixOS for the Xiaomi POCO X3 Pro (vayu)

🇩🇪 [Deutsche Version](README.de.md)

Build scripts, flash script and a one-click GitHub Actions workflow that produce a
[Mobile NixOS](https://github.com/mobile-nixos/mobile-nixos) image for the
**Xiaomi POCO X3 Pro** (codename **vayu**, Snapdragon 860 / SM8150).

> ⚠️ **Experimental, unofficial port.** vayu is not supported by upstream Mobile NixOS.
> This repo adds its own device definition. Kernel (7.0, qualcomm-sm8150 tree with
> the vayu patches), firmware and boot parameters come from the
> [Tuxphone port for vayu](https://github.com/dd6ds/Poco_X3_Pro-tux-phone), which boots
> on this phone; boot.img offsets come from the postmarketOS port.
> Flashing **erases the userdata partition**. Make a backup and only continue if you
> know how to restore the stock ROM with fastboot.

---

## Contents

```
.
├── build.sh                    # builds the image (local, docker or CI)
├── flash.sh                    # flashes the image via fastboot (copied into every build)
├── mobile-nixos.rev            # pinned mobile-nixos commit (reproducible builds)
├── device/xiaomi-vayu/         # Mobile NixOS device definition
│   ├── default.nix             #   boot.img layout, USB gadget, SoC, firmware
│   ├── kernel/default.nix      #   kernel source (qualcomm-sm8150 7.0, pinned + sha512)
│   ├── kernel/patches/         #   vayu patches (from the Tuxphone port)
│   ├── kernel/*.config         #   config base + fragments → config.aarch64
│   ├── qcom-services.nix       #   qrtr-ns, rmtfs, pd-mapper, tqftpserv (modem/Wi-Fi)
│   └── firmware/default.nix    #   proprietary firmware (GPU, DSP, modem, WiFi, touch)
├── config/
│   ├── default.nix             # entry point, selects the variant
│   ├── common.nix              # user, password, SSH, locale … (edit here!)
│   ├── phosh.nix               # variant "phosh": touch UI
│   └── minimal.nix             # variant "minimal": no GUI, debug access via USB
└── .github/workflows/build.yml # GitHub Actions: build per click
```

## Workflow overview

```mermaid
flowchart LR
  A[Run workflow<br/>Actions tab] --> B[ARM runner<br/>ubuntu-24.04-arm]
  B --> C[build.sh<br/>mobile-nixos + device/vayu]
  C --> D[boot.img<br/>system.img.zst<br/>flash.sh]
  D --> E[Release / Artifact]
  E --> F[Download on PC]
  F --> G[./flash.sh<br/>fastboot]
  G --> H[📱 NixOS on vayu]
```

---

## 1. Build with GitHub Actions (one click)

1. Push this folder to a GitHub repository:
   ```bash
   git init && git add . && git commit -m "Mobile NixOS for vayu"
   git remote add origin git@github.com:<you>/<repo>.git
   git push -u origin main
   ```
2. On GitHub: **Actions** → **Build Mobile NixOS (POCO X3 Pro / vayu)** → **Run workflow**.
3. Choose the options:

   | Input | Meaning |
   |---|---|
   | `variant` | `phosh` (touch UI) or `minimal` (no GUI, for bring-up/debugging) |
   | `panel` | `tianma` or `huaxing` – the display panel of your phone. The wrong one gives a black screen |
   | `mobile_nixos_rev` | empty = commit from `mobile-nixos.rev`, or a branch/commit |
   | `runner` | `ubuntu-24.04-arm` = native aarch64, fast (free for **public** repos). `ubuntu-24.04` = cross-compile on x86, works everywhere but takes many hours |
   | `release` | publish the result as a (pre-)release |

4. After the run (roughly 1–2 h on the ARM runner, mostly the kernel and image build):
   - **Releases** → tag `nixos-vayu-<variant>-<date>` → download all files, or
   - the run page → **Artifacts** (kept for 14 days).

> **Private repository?** GitHub's ARM runners are free only for public repos.
> Use `runner: ubuntu-24.04` (slow cross build), a paid larger runner, or a
> self-hosted aarch64 runner (enter its label in the workflow).

Files bigger than 1.9 GB are split into `system.img.zst.part-00, -01, …` because
GitHub release assets are limited to 2 GB. `flash.sh` joins them automatically.

## 2. Build locally

Requirements: [Nix](https://nixos.org/download) (or Docker/Podman), `git`, `zstd`,
about **30–40 GB free disk space**.

```bash
./build.sh                  # variant phosh
./build.sh -v minimal       # debug variant
./build.sh -p huaxing       # phone with the Huaxing panel (default: tianma)
./build.sh -r development   # newest mobile-nixos instead of the pinned commit
./build.sh --docker         # no local Nix: builds inside the nixos/nix container
```

The output lands in `out/nixos-vayu-<variant>-<date>/`.

How aarch64 code is built (`-m/--mode`, default `auto`):

| Mode | When | Speed |
|---|---|---|
| `native` | host is aarch64 | fast, almost everything from cache.nixos.org |
| `emulated` | x86 host with `extra-platforms = aarch64-linux` + qemu binfmt (NixOS: `boot.binfmt.emulatedSystems = [ "aarch64-linux" ];`) | medium, cache is used, kernel is compiled emulated |
| `cross` | everything else | slow, almost everything is compiled |

## 3. Flash the phone

Requirements:
- **Unlocked bootloader** (Xiaomi Mi Unlock).
- `fastboot` and `zstd` on the PC (Arch/Manjaro: `pacman -S android-tools zstd`,
  Debian/Ubuntu/Mint: `apt install fastboot zstd`); optional `img2simg`
  (package `android-sdk-libsparse-utils` / `android-tools`) speeds up flashing.
- Backup of your data — **userdata is erased**.

Steps:
1. Turn the phone off, hold **Power + Volume-Down** → fastboot screen.
2. Connect USB.
3. In the downloaded/built folder:
   ```bash
   ./flash.sh
   ```
   The script verifies the checksums, checks that the device really is `vayu`
   and the bootloader is unlocked, asks for confirmation (`YES`), flashes
   `boot.img` → `boot` and the root filesystem → `userdata`, then reboots.

Options:

| Option | Effect |
|---|---|
| `--boot-only` | only flash `boot.img` (kernel/initrd update, data is kept) |
| `--test-boot` | `fastboot boot boot.img` – boot once from RAM, nothing is written |
| `--erase-dtbo` | erase the `dtbo` partition (try this if it bootloops back to fastboot) |
| `--recovery` | also flash `recovery.img` (replaces TWRP/OrangeFox) |
| `--no-reboot` | stay in fastboot |
| `--force` | skip the device check |
| `-y` | no confirmation prompt |
| `-d DIR` | folder with the images |

**Login:** user `nixos`, password/PIN `1234` → change it immediately with `passwd`.
On first boot the root filesystem grows to the full size of userdata, which can take a moment.

### Back to Android / Ubuntu Touch
Flash a Xiaomi fastboot ROM for vayu (`flash_all.bat`/`flash_all.sh` or Mi Flash Tool),
or reinstall Ubuntu Touch with its installer. If you used `--erase-dtbo`, the
fastboot ROM restores `dtbo` as well.

---

## 4. Customize

- **User, password, SSH key, locale:** `config/common.nix`
  (`openssh.authorizedKeys.keys` for password-less SSH).
- **Packages / services:** add NixOS options to `config/common.nix` or a variant file.
- **New variant:** create `config/<name>.nix`, build with `./build.sh -v <name>`
  and add the name to the `variant` options in `.github/workflows/build.yml`.
- **Update mobile-nixos:** write a new commit into `mobile-nixos.rev`
  (or try it first with `-r <commit>` / the workflow input).
- **Kernel:** source + sha512 in `device/xiaomi-vayu/kernel/default.nix`, patches in
  `kernel/patches/`. The config is generated – edit `config-sm8150.aarch64`,
  `vayu.config` (Tuxphone fragment) or `nixos.config`, then run
  `scripts/make-kernel-config.sh --docker` to regenerate `config.aarch64`.

After the first boot, the system can be changed directly on the phone with a normal
NixOS configuration – or you rebuild the image and use `--boot-only` / full flash.

## 5. Status & troubleshooting

The kernel and firmware are the ones that run Tuxphone on this phone (display,
touch, Wi-Fi, sound, calls, SMS, cameras). **This NixOS build itself is still
untested on hardware.** Not ported yet from Tuxphone: the ALSA UCM audio profile,
the call-audio service, and the patched ModemManager.

**Cameras:** use the **Camera** app (GNOME Snapshot); it uses libcamera with the
Tuxphone tuning files (image computed on the GPU, no autofocus). Megapixels from
the Mobile NixOS example does not support this phone. `cam -l` lists the cameras.

> **Display panel:** the POCO X3 Pro ships with a Tianma or a Huaxing panel. The
> image is built for one (`panel` input / `-p`). Wrong panel = black screen after
> the POCO logo; build the other one and flash with `./flash.sh --boot-only`.

> **Coming from Tuxphone (U-Boot):** Mobile NixOS replaces U-Boot in `boot` and
> the system in `userdata`. Fastboot (Volume-Down + Power) still works. Back to
> Tuxphone: run its `flash.sh --panel <panel>`.

| Problem | Try |
|---|---|
| Bootloop back into fastboot | `./flash.sh --boot-only --erase-dtbo` |
| Black screen after the POCO logo | wrong panel? build the other `panel` and `./flash.sh --boot-only` |
| Still black / stuck at boot | build `-v minimal`, then `scripts/debug-bootimg.sh boot.img debug.img` and `fastboot boot debug.img`; the kernel log is at `http://172.16.42.1:22/report.txt` (USB network, host 172.16.42.2/24) |
| Kernel fails to build with a newer compiler | pin an older `mobile-nixos.rev` (older nixpkgs/GCC) or update the kernel commit |
| `cachix/install-nix-action` / ARM runner unavailable | use `runner: ubuntu-24.04` or a self-hosted runner |
| Disk full in CI | the workflow already frees ~20 GB; use `minimal` or a bigger runner |

## Credits & licenses

- [Mobile NixOS](https://github.com/mobile-nixos/mobile-nixos) (MIT)
- [postmarketOS pmaports](https://gitlab.com/postmarketOS/pmaports) – device data for vayu
- [qualcomm-sm8150/linux](https://gitlab.postmarketos.org/soc/qualcomm-sm8150/linux) (GPL-2.0) and the [Tuxphone vayu port](https://github.com/dd6ds/Poco_X3_Pro-tux-phone) (patches)
- [alinasrullayev/firmware-xiaomi-vayu](https://gitlab.com/alinasrullayev/firmware-xiaomi-vayu) – proprietary firmware without a redistribution license. The built `system.img` contains it, so a public release redistributes it; set `release: false` if you want to avoid that.
