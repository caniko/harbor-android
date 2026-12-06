{
  pkgs,
  lib,
  tests,
}:
if pkgs.stdenv.hostPlatform.isLinux
then tests
else
  # APK derivations support Linux build hosts. Retain API checks elsewhere.
  builtins.removeAttrs tests [
    "mkAndroidFlavorTable-shape"
    "mkAndroidApk-shape"
    "mkAndroidApk-hermetic"
    "mkAndroidApk-hermetic-runtime"
    "mkExpoAndroidApk-available"
    "mkExpoAndroidApk-rejects-invalid-lockfile"
  ]
  // {
    mkAndroidApk-unsupported-host = let
      unsupported =
        builtins.tryEval
        (lib.mkAndroidApk {
          inherit pkgs;
          androidSdk = pkgs.emptyDirectory;
          rustToolchain = pkgs.emptyDirectory;
          workspaceSrc = ./.;
          cargoPkg = "platform-policy-fixture";
          gradleModule = ":app";
          jniLibsDir = "android/app/src/main/jniLibs";
          apkOutPath = "android/app/build/outputs/apk/debug/app-debug.apk";
        }).drvPath;
    in
      assert !unsupported.success;
        pkgs.runCommand "check-mkAndroidApk-unsupported-host" {} "touch $out";

    mkExpoAndroidApk-unsupported-host = let
      unsupported =
        builtins.tryEval
        (lib.mkExpoAndroidApk {
          inherit pkgs;
          pname = "platform-policy-fixture";
          version = "1.0.0";
          src = ./.;
          androidSdk = pkgs.emptyDirectory;
          gradleDepsFile = builtins.toFile "expo-deps.json" (builtins.toJSON {"!version" = 1;});
        }).drvPath;
    in
      assert !unsupported.success;
        pkgs.runCommand "check-mkExpoAndroidApk-unsupported-host" {} "touch $out";
  }
