---
title: flutter run -d windows fails (generator mismatch, Firebase SDK, MSVC 2026)
status: done
created: 2026-11-11
updated: 2026-11-11
area: tooling
---
## Request
`flutter run -d windows` fails: "generator : Visual Studio 16 2019 Does not match the generator used previously: Visual Studio 17 2022". flutter doctor now shows Visual Studio Community 2026 18.12.0.

## Actions
- Read build/windows/x64/CMakeCache.txt: previous build used `Visual Studio 17 2022`, instance `E:/VS Code`.
- Read Flutter SDK `packages/flutter_tools/lib/src/windows/visual_studio.dart` (Flutter 3.35.6): `cmakeGenerator` maps major 17 to "Visual Studio 17 2022" and everything else to "Visual Studio 16 2019".
- No files changed.

## Outcome
Root cause: Flutter 3.35.6 doesn't know VS 2026 (major 18), so it falls back to the VS 2019 generator. The stale cache causes the visible error; deleting it alone would still fail because the generator is wrong for VS 2026.
Fix given to user: `flutter upgrade` (newer Flutter maps VS 18 to "Visual Studio 18 2026"), then delete `build/windows` (or `flutter clean`) and rerun. Alternative: install VS 2022 Build Tools with the C++ workload alongside VS 2026.

## Round 2 (after flutter upgrade to 3.47.9)
### Request
Error now: "generator : Visual Studio 18 2026 Does not match the generator used previously: Visual Studio 17 2022".
### Actions
- Deleted `build/windows` (stale VS 2022 CMake cache; build output only).
- `flutter build windows --debug` then failed in firebase_core CMake: `build/windows/x64/extracted/firebase_cpp_sdk_windows` had no CMakeLists.txt. Zip (957 MB, 9 GB unpacked) was intact; CMake `file(ARCHIVE_EXTRACT)` left only empty folders and later runs skip it ("Using cached extracted Firebase SDK"). Re-extracted the zip with Python into `build/windows/x64/extracted`.
- Compile then failed with VS 2026 / MSVC 14.52:
  - firebase_auth: C4238 treated as error (/WX) -> added `/wd"4238"` to APPLY_STANDARD_SETTINGS in `windows/CMakeLists.txt`.
  - webview_windows, permission_handler_windows: STL1011 `<experimental/coroutine>` hard error -> added `add_compile_definitions(_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS)` in `windows/CMakeLists.txt`.
  - rive_common: needs ClangCL toolset (not installed; only v145). `rive` was unused in lib/ -> removed `rive: ^0.13.18` from `pubspec.yaml`, ran `flutter pub get` (pubspec.lock updated).
- `flutter build windows --debug` -> Built build/windows/x64/runner/Debug/code.exe.
### Outcome
Windows debug build succeeds. Changes not committed.

## Follow-ups
- If `flutter clean` / deleting build/windows triggers the broken Firebase SDK extract again, re-extract the zip manually (or set FIREBASE_CPP_SDK_DIR to a permanent extracted copy outside build/).
- If rive animations are wanted later, install VS components "C++ Clang Compiler for Windows" + "MSBuild support for LLVM (clang-cl) toolset" and re-add rive.
- Check the Android build still works after the rive removal.
- `flutter doctor --android-licenses` still pending.
