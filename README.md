# TunnelXR

Open cave survey drawings in a desktop plan view, explore passages in 3D
and collaborate with another desktop or VR user over WebRTC.

## Run directly from GitHub

On x86-64 Linux with Nix flakes enabled and a working Vulkan driver, run

```sh
nix run github:goatchurchprime/TunnelXR#desktop
```

If Nix reports that experimental features are disabled, use

```sh
nix --extra-experimental-features 'nix-command flakes' run github:goatchurchprime/TunnelXR#desktop
```

The first run needs internet access. Nix fetches Godot 4.8, the pinned
add-ons (including native libraries) and the TunnelX symbol library, then
imports the project. You can run from any directory without installing
Godot or cloning a sibling project.

## Updates

Repeat the same command for normal launches. To check GitHub immediately
after a new push, close TunnelXR and run

```sh
nix run --refresh github:goatchurchprime/TunnelXR#desktop
```

Nix can reuse unchanged store paths for Godot and the add-ons. A new
project build repeats the Godot import. Removing cached store paths can
require downloads again. Avatar packs are cached separately by content hash.

## Start a session

1. In **Plan**, use **File → Open** to load a TunnelX drawing, or choose
   **Expo drawings**. The initial project is empty.
2. To host, choose **Network & voice → WebRTC (mqtt signal) → As server**.
   Agree on a room name with the other participant. They should use the
   same room and choose **As client**. Save local edits before joining
   another project.
3. Press **Tab** to switch between the full display and the tablet.
   In **Call**, turn on your camera to share the avatar view.

TunnelVR is built in. Select Test-Kun (0001) or TaliVali (0002) to
download and cache a verified avatar pack. Return to TunnelVR with 0000.
Private avatars require separate authorisation. Settings and downloaded
packs live in Godot's user data directory outside the Nix store.

The desktop starts in simulator mode. An OpenXR initialisation message
followed by `XRSimulator active` is expected without a headset.

## Run from a checkout

```sh
git clone https://github.com/goatchurchprime/TunnelXR.git
cd TunnelXR
nix run .#desktop
```

This repository contains the Intercom desktop and VR scene sources. The
desktop launcher uses [desktop.nix](desktop.nix) and [addons.jsonc](addons.jsonc).
It does not require Git LFS, terrain scans, drone imagery or avatar models
in the checkout. Test fixtures for the drawing regressions are external
Expo drawings. See [avatar credits](credits/) and the
[GenericXR license](docs/GenericXR-LICENSE.txt).
