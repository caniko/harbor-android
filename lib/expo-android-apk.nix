# Build an Expo/React Native APK from a prepared source with JS dependencies.
# Use preBuild to prepare the Android project or stage local dependencies.
{mkAndroidSdk}: {
  pkgs,
  pname,
  version,
  src,
  androidSdk ? null,
  platformVersions ? ["35"],
  buildToolsVersions ? ["35.0.0"],
  ndkVersions ? [],
  includeNDK ? (ndkVersions != []),
  extraSdkComposeArgs ? {},
  gradleDepsFile ? null,
  mitmCache ? null,
  gradle ? pkgs.gradle,
  jdk ? pkgs.jdk17,
  nodejs ? pkgs.nodejs,
  androidDir ? "android",
  gradleTask ? "assembleRelease",
  apkOutPath ? "app/build/outputs/apk/release/app-release.apk",
  apkFileName ? "${pname}-${version}.apk",
  preBuild ? "",
  gradleFlags ? [],
  aapt2 ? null,
  extraNativeBuildInputs ? [],
  extraEnv ? {},
  unavailableReason ? null,
  lib ? pkgs.lib,
}: let
  nonEmptyString = value: builtins.isString value && value != "";
  validRelativePath = value:
    nonEmptyString value
    && !(lib.hasPrefix "/" value)
    && !(builtins.elem ".." (lib.splitString "/" value));
  validLockPath =
    builtins.isPath gradleDepsFile
    || (nonEmptyString gradleDepsFile
      && lib.hasPrefix "/" gradleDepsFile
      && builtins.all (entry: entry.path or false) (builtins.attrValues (builtins.getContext gradleDepsFile)));
  lockData = builtins.fromJSON (builtins.readFile gradleDepsFile);

  available = gradleDepsFile != null;
  status =
    if available
    then "available"
    else "unavailable";
  effectiveReason =
    if unavailableReason != null
    then unavailableReason
    else "harbor-android: ${pname} is unavailable because its offline Gradle dependencies are not pinned. Record them with nixpkgs' Gradle dependency updater and pass the resulting deps.json as `gradleDepsFile`.";
  state =
    {
      inherit status available;
      unavailable = !available;
      harborExpoAndroidApk =
        {
          inherit status available pname version androidDir gradleTask apkOutPath platformVersions buildToolsVersions ndkVersions gradleDepsFile;
        }
        // lib.optionalAttrs available {inherit apkFileName;}
        // lib.optionalAttrs (!available) {reason = effectiveReason;};
    }
    // lib.optionalAttrs (!available) {reason = effectiveReason;};
in
  assert lib.assertMsg (nonEmptyString pname)
  "harbor-android: mkExpoAndroidApk `pname` must be a non-empty string";
  assert lib.assertMsg (nonEmptyString version)
  "harbor-android: mkExpoAndroidApk `version` must be a non-empty string";
  assert lib.assertMsg (validRelativePath androidDir)
  "harbor-android: mkExpoAndroidApk `androidDir` must be a non-empty relative path without `..`";
  assert lib.assertMsg (nonEmptyString gradleTask && builtins.match ":?[[:alnum:]_][[:alnum:]_.-]*(:[[:alnum:]_][[:alnum:]_.-]*)*" gradleTask != null)
  "harbor-android: mkExpoAndroidApk `gradleTask` must be a single Gradle task name or path";
  assert lib.assertMsg (validRelativePath apkOutPath && lib.hasSuffix ".apk" apkOutPath)
  "harbor-android: mkExpoAndroidApk `apkOutPath` must be a relative .apk path without `..`";
  assert lib.assertMsg (nonEmptyString apkFileName && !(lib.hasInfix "/" apkFileName) && lib.hasSuffix ".apk" apkFileName)
  "harbor-android: mkExpoAndroidApk `apkFileName` must be a .apk filename without directories";
  assert lib.assertMsg (unavailableReason == null || nonEmptyString unavailableReason)
  "harbor-android: mkExpoAndroidApk `unavailableReason` must be null or a non-empty string";
  assert lib.assertMsg (aapt2 == null || builtins.isPath aapt2 || (nonEmptyString aapt2 && lib.hasPrefix "/" aapt2))
  "harbor-android: mkExpoAndroidApk `aapt2` must be null, a path, or an absolute path string";
    if !available
    then
      pkgs.runCommand "${pname}-unavailable" {
        passthru = state;
        meta.description = "${pname} Expo Android APK (unavailable: Gradle dependencies not pinned)";
      } ''
        printf '%s\n' ${lib.escapeShellArg effectiveReason} >&2
        exit 1
      ''
    else
      assert lib.assertMsg (pkgs.stdenv.hostPlatform.isLinux)
      "harbor-android: mkExpoAndroidApk requires a Linux build host";
      assert lib.assertMsg (validLockPath && builtins.pathExists gradleDepsFile)
      "harbor-android: mkExpoAndroidApk `gradleDepsFile` must be a readable JSON source path or absolute path string, not a derivation output";
      assert lib.assertMsg (builtins.isAttrs lockData && (lockData."!version" or null) == 1)
      "harbor-android: mkExpoAndroidApk `gradleDepsFile` must contain a nixpkgs Gradle dependency lockfile (JSON object with `!version` set to 1)";
      assert lib.assertMsg (aapt2 != null || (builtins.isList buildToolsVersions && buildToolsVersions != []))
      "harbor-android: mkExpoAndroidApk requires `aapt2` or non-empty `buildToolsVersions` to locate the SDK aapt2 binary"; let
        resolvedSdk =
          if androidSdk != null
          then androidSdk
          else
            mkAndroidSdk {
              inherit pkgs platformVersions buildToolsVersions ndkVersions includeNDK;
              extraComposeArgs = extraSdkComposeArgs;
            };
        sdkPackage = resolvedSdk.androidsdk or resolvedSdk;
        sdkRoot = "${sdkPackage}/libexec/android-sdk";
        resolvedAapt2 =
          if aapt2 != null
          then "${aapt2}"
          else "${sdkRoot}/build-tools/${lib.last buildToolsVersions}/aapt2";
        apk = "${androidDir}/${apkOutPath}";
        gradleArgs = gradleFlags ++ ["-Pandroid.aapt2FromMavenOverride=${resolvedAapt2}" "--no-daemon" gradleTask];
      in
        pkgs.stdenv.mkDerivation {
          inherit pname version src preBuild;
          strictDeps = true;
          nativeBuildInputs = [gradle jdk nodejs sdkPackage] ++ extraNativeBuildInputs;
          env = extraEnv;

          ANDROID_HOME = sdkRoot;
          ANDROID_SDK_ROOT = sdkRoot;
          JAVA_HOME = jdk;
          mitmCache =
            if mitmCache != null
            then mitmCache
            else
              gradle.fetchDeps {
                pkg = {inherit pname;};
                data = lockData;
              };

          configurePhase = ''
            export HOME="$NIX_BUILD_TOP/home"
            export GRADLE_USER_HOME="$NIX_BUILD_TOP/gradle-home"
            mkdir -p "$HOME" "$GRADLE_USER_HOME"
            runHook preConfigure
            runHook postConfigure
          '';

          # --offline would prevent Gradle from resolving through the local replay proxy.
          buildPhase = ''
            runHook preBuild
            if [ ! -x ${lib.escapeShellArg resolvedAapt2} ]; then
              printf 'error: SDK aapt2 is not executable: %s\n' ${lib.escapeShellArg resolvedAapt2} >&2
              exit 1
            fi
            (cd -- ${lib.escapeShellArg androidDir} && gradle ${lib.escapeShellArgs gradleArgs})
            runHook postBuild
          '';

          installPhase = ''
            runHook preInstall
            apk=${lib.escapeShellArg apk}
            if [ ! -f "$apk" ]; then
              printf 'error: Gradle succeeded but APK was not found at %s\n' "$apk" >&2
              exit 1
            fi
            install -Dm644 -- "$apk" "$out/"${lib.escapeShellArg apkFileName}
            runHook postInstall
          '';

          passthru = state;
          meta = {
            description = "${pname} Expo Android APK";
            platforms = ["x86_64-linux" "aarch64-linux"];
          };
        }
