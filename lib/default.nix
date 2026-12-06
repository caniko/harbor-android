{harbor-meta}: let
  packageTests =
    if harbor-meta != null
    then harbor-meta.packageTests
    else throw "harbor-android: package-test helpers require the harbor-meta flake input";
  mkAndroidSdk = import ./android-sdk.nix;
in {
  timezone = harbor-meta.timezone;
  inherit packageTests mkAndroidSdk;
  mkAndroidDevShell = import ./android-dev-shell.nix {inherit harbor-meta;};
  findLocalMavenCache = import ./android-maven-cache.nix;
  mkAndroidApk = import ./android-apk.nix {inherit packageTests;};
  mkExpoAndroidApk = import ./expo-android-apk.nix {inherit mkAndroidSdk;};
  mkAndroidApkDevBuilder = import ./android-apk-dev-builder.nix {inherit packageTests;};
  mkAndroidFlavorTable = import ./android-flavor-table.nix {inherit packageTests;};
  mkAndroidDeviceTools = import ./android-device.nix;
}
