---
title: APK attempt, then Windows release package + installer
status: done
created: 2026-11-24
updated: 2026-11-24
area: tooling
---
## Request
Build an APK (notify when done), saved to a project folder renewed every build; asked whether it works on
another device like on this one. Then: cancel the APK, make a Windows release that works the same after
installing on another PC.

## Actions
- `flutter build apk --release` failed 4x on Flutter's minimum Android tool versions. Bumped:
  `android/gradle/wrapper/gradle-wrapper.properties` Gradle 8.12 -> 8.14.3; `android/settings.gradle.kts`
  AGP 8.9.1 -> 8.11.1, Kotlin 2.1.0 -> 2.2.20; `android/gradle.properties` +
  `kotlin.jvm.target.validation.mode=warning` (tflite_flutter Java 11 vs Kotlin 21). Flutter migrator itself
  added `android.builtInKotlin=false` / `android.newDsl=false`.
- `android/app/build.gradle.kts`: Sync task copies release APK to `<project>/apk/zari-release.apk` after each
  assembleRelease. `.gitignore`: `/apk/`, `/windows-release/`.
- APK build cancelled at user's request (never completed; last attempt untested).
- User then asked to delete the APK: all android/ edits above reverted with `git checkout`, `/apk/` removed
  from .gitignore, deleted android/build/ and build/app/ (1.4 GB Gradle output). No APK or apk/ folder had
  been produced. android/ platform folder itself kept.
- Privacy check: firestore.rules + database.rules.json allow only users/{own uid}; engine sync uses the
  signed-in user's token. Local data is per Windows user (Documents\ZARI_Data). Package holds no collected
  data, but the bundled models were trained on this PC's usage (labels = 11 app names).
- Checked portability: data collection, RAM manager, app launch, installed-apps scan, engine are Windows-only
  (PowerShell/netsh/C# engine) -> Android build would be UI + login + chatbot + sync only. No hardcoded
  machine paths found in lib/ or ZariBackend/. Engine models in assets/models == C:\ZARI\models (md5).
- New `scripts/build_windows_release.ps1`: flutter build windows + dotnet publish; assembles
  `windows-release/ZARI/{app,engine,scripts}` + installer, bundles MSVC runtime DLLs, zips to
  `windows-release/ZARI-windows.zip`. Deletes and rebuilds the folder every run.
- New `scripts/windows-installer/{Install,Uninstall}.{bat,ps1}`: per-user install to
  `%LOCALAPPDATA%\Programs\ZARI`, registers logon task + watchdog via install_background_collector.ps1,
  writes engine\zari_repo.txt (retrain script), Desktop + Start menu shortcuts. Uninstall also kills the
  watchdog and removes its Startup .vbs (existing uninstall script left both behind).

## Outcome
- `windows-release/ZARI-windows.zip` 73.6 MB (folder 151 MB): app (code.exe + plugins + MSVC DLLs), engine
  (self-contained ZariBackend.exe + 5 models), scripts, Install/Uninstall.
- Install.ps1 / Uninstall.ps1 parse clean; packaged code.exe started and ran 10 s (then killed).
- Installer NOT run on this PC (would re-point this PC's live scheduled task); untested on a second PC.
- blobs/libtensorflowlite_c-win.dll absent (also on this PC): app-side TFLite uses its fallback predictor;
  engine (C# forest/MLP) does the real predictions, so behaviour matches this PC.

## Follow-ups
- Retraining on the other PC needs Python 3 + numpy, pandas, scikit-learn, tensorflow.
- Firebase login/sync need internet; WebView2 runtime (preinstalled on Win 10/11).
