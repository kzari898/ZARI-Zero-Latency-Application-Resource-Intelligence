// ============================================================
//  services/zari_data_dir.dart
//  Documents\ZARI_Data – the folder shared with the background engine
//  (C# Environment.SpecialFolder.MyDocuments). path_provider asks Windows
//  for the real Documents folder (SHGetKnownFolderPath), so OneDrive or any
//  other redirection is followed; no hard-coded USERPROFILE guesses.
// ============================================================

import 'dart:io';

import 'package:path_provider/path_provider.dart';

Directory? _cached;

Future<Directory> zariDataDir() async =>
    _cached ??= Directory('${(await getApplicationDocumentsDirectory()).path}${Platform.pathSeparator}ZARI_Data');

/// A file in Documents\ZARI_Data.
Future<File> zariDataFile(String name) async =>
    File('${(await zariDataDir()).path}${Platform.pathSeparator}$name');
