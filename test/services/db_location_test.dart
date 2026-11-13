import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zari/services/sqlite_service.dart';

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('zari_db_'));
  tearDown(() => tmp.deleteSync(recursive: true));

  test('copies the old database with its WAL file once, keeps the old one', () async {
    final from = '${tmp.path}/old.db', to = '${tmp.path}/new.db';
    File(from).writeAsStringSync('main');
    File('$from-wal').writeAsStringSync('wal');

    expect(await DatabaseHelper.migrateLegacyDb(from, to), isTrue);
    expect(File(to).readAsStringSync(), 'main');
    expect(File('$to-wal').readAsStringSync(), 'wal');   // uncommitted changes come along
    expect(File(from).existsSync(), isTrue);

    File(from).writeAsStringSync('changed');
    expect(await DatabaseHelper.migrateLegacyDb(from, to), isFalse);   // never overwrites
    expect(File(to).readAsStringSync(), 'main');
  });

  test('nothing to do when there is no old database', () async {
    expect(await DatabaseHelper.migrateLegacyDb('${tmp.path}/none.db', '${tmp.path}/new.db'), isFalse);
    expect(File('${tmp.path}/new.db').existsSync(), isFalse);
  });
}
