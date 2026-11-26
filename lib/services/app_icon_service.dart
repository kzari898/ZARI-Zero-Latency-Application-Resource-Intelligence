// ============================================================
//  services/app_icon_service.dart
//  Real Windows icons for the apps ZARI predicts and lists.
//  An app label ("spotify") or process name ("msedge.exe") is
//  resolved to its .exe through Documents\ZARI_Data\app_paths.json
//  (written by the engine), and the shell's own icon for that exe
//  (Store apps included) is saved once, at 96 px with alpha, to
//  %LOCALAPPDATA%\ZARI\icons. Requests are batched: one PowerShell
//  run extracts every icon a screen asks for.
// ============================================================

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'zari_data_dir.dart';

class AppIconService {
  AppIconService._();
  static final AppIconService instance = AppIconService._();

  Map<String, String>? _byLabel; // "spotify" -> exe
  Map<String, String>? _byExe;   // "spotify.exe" -> exe
  Future<void>? _loading;
  final _icons = <String, Future<File?>>{};
  final _queue = <(String exe, File out, Completer<File?> done)>[];
  Timer? _batch;

  /// The icon file for an app label or process name, or null when unknown.
  Future<File?> iconFor(String name) =>
      _icons.putIfAbsent(name.trim().toLowerCase(), () => _resolve(name.trim().toLowerCase()));

  Future<File?> _resolve(String name) async {
    if (!Platform.isWindows || name.isEmpty) return null;
    await (_loading ??= _loadPaths());
    final exe = _byLabel![name] ??
        _byExe![name.endsWith('.exe') ? name : '$name.exe'] ??
        _byLabel![name.replaceAll(RegExp(r'\.exe$'), '')];
    if (exe == null) return null;

    final dir = Directory('${Platform.environment['LOCALAPPDATA'] ?? Directory.systemTemp.path}\\ZARI\\icons');
    final out = File('${dir.path}\\${_fileKey(exe)}.png');
    if (await out.exists()) return out;
    await dir.create(recursive: true);

    final done = Completer<File?>();
    _queue.add((exe, out, done));
    _batch ??= Timer(const Duration(milliseconds: 150), () => _run(dir));
    return done.future;
  }

  Future<void> _loadPaths() async {
    _byLabel = {};
    _byExe = {};
    try {
      final f = await zariDataFile('app_paths.json');
      if (!await f.exists()) return;
      final map = (jsonDecode(await f.readAsString()) as Map).cast<String, dynamic>();
      for (final e in map.entries) {
        final exe = e.value as String;
        _byLabel![e.key.toLowerCase()] = exe;
        _byExe!.putIfAbsent(exe.split(RegExp(r'[\\/]')).last.toLowerCase(), () => exe);
      }
    } catch (e) {
      debugPrint('[AppIconService] app_paths.json: $e');
    }
  }

  Future<void> _run(Directory dir) async {
    final jobs = [..._queue];
    _queue.clear();
    _batch = null;
    try {
      final script = File('${dir.path}\\extract.ps1');
      if (!await script.exists() || await script.readAsString() != _script) {
        await script.writeAsString(_script);
      }
      // Paths go through a file, never through the command line.
      final list = File('${dir.path}\\jobs-${DateTime.now().microsecondsSinceEpoch}.txt');
      await list.writeAsString(jobs.map((j) => '${j.$1}|${j.$2.path}').join('\n'));
      await Process.run('powershell',
          ['-NoProfile', '-NonInteractive', '-ExecutionPolicy', 'Bypass', '-File', script.path, '-list', list.path]);
      await list.delete().catchError((_) => list);
    } catch (e) {
      debugPrint('[AppIconService] extract: $e');
    }
    for (final j in jobs) {
      j.$3.complete(await j.$2.exists() ? j.$2 : null);
    }
  }

  static String _fileKey(String exe) {
    final k = exe.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    return k.length > 90 ? k.substring(k.length - 90) : k;
  }

  /// Shell image of an exe (IShellItemImageFactory, icon only), saved with its alpha channel.
  static const _script = r'''
param([string]$list)
Add-Type -AssemblyName System.Drawing
Add-Type -ReferencedAssemblies System.Drawing @"
using System; using System.Runtime.InteropServices; using System.Drawing; using System.Drawing.Imaging;
public static class ZariShellIcon {
  [DllImport("shell32.dll", CharSet=CharSet.Unicode, PreserveSig=false)]
  static extern void SHCreateItemFromParsingName(string path, IntPtr pbc, ref Guid riid, out IShellItemImageFactory f);
  [DllImport("gdi32.dll")] static extern bool DeleteObject(IntPtr h);
  [ComImport, Guid("bcc18b79-ba16-442f-80c4-8a59c30c463b"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
  interface IShellItemImageFactory { void GetImage(SIZE size, int flags, out IntPtr phbm); }
  [StructLayout(LayoutKind.Sequential)] struct SIZE { public int cx, cy; public SIZE(int x, int y) { cx = x; cy = y; } }
  public static void Save(string exe, string png, int px) {
    var iid = new Guid("bcc18b79-ba16-442f-80c4-8a59c30c463b");
    IShellItemImageFactory f; SHCreateItemFromParsingName(exe, IntPtr.Zero, ref iid, out f);
    IntPtr h; f.GetImage(new SIZE(px, px), 0x1 | 0x4, out h);
    try {
      using (var b = Image.FromHbitmap(h)) {
        var bd = b.LockBits(new Rectangle(0, 0, b.Width, b.Height), ImageLockMode.ReadOnly, b.PixelFormat);
        using (var o = new Bitmap(b.Width, b.Height, bd.Stride, PixelFormat.Format32bppArgb, bd.Scan0)) o.Save(png, ImageFormat.Png);
        b.UnlockBits(bd);
      }
    } finally { DeleteObject(h); }
  }
}
"@
foreach ($line in Get-Content -LiteralPath $list) {
  $p = $line.Split('|')
  if ($p.Length -eq 2 -and (Test-Path -LiteralPath $p[0])) { try { [ZariShellIcon]::Save($p[0], $p[1], 96) } catch {} }
}
''';
}
