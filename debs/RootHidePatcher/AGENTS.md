# RootHidePatcher source notes

## Fixed package version
The package control file `control` is pinned to `2.0.0`. Do not bump it for follow-up maintenance or optimization changes unless the user explicitly changes this policy.

## pkgmirror handling
When AutoPatches mode is used, `patch.sh` must retain `var/mobile/Library/pkgmirror/DEBIAN.<Package>/control` in the converted package. The installed `rootless-compat` AutoPatches binary reads this control file at runtime to locate the package's rootless paths. The original patch script copies the staged package metadata there before adding marker symlinks. Removing it would break the converted tweak's compatibility behavior.

The host device's existing `/var/mobile/Library/pkgmirror` is also runtime state used by AutoPatches. Do not delete it automatically after conversion: the patcher cannot safely distinguish this package's records from other converted packages, and deleting it can break previously converted tweaks.

## .roothidepatch marker
The `.roothidepatch` suffix is how PatchLoader discovers the AutoPatches module for each Mach-O image. AutoPatches mode must keep its marker symlinks; removing them prevents the compatibility module from loading. DynamicPatches markers are also required for binaries that need the selected patch module.

## Build limitation
This is an Xcode/Theos project. The on-device environment has no xcodebuild or Theos, so the app cannot be rebuilt here. Shell syntax and package metadata can be checked locally.
