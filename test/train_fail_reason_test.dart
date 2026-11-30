import 'package:zari/screens/settings/settings_screen.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('names the real cause of a failed training run', () {
    expect(trainFailReason(9009, 'Python was not found; run without arguments...'), contains('not installed'));
    expect(trainFailReason(1, "ModuleNotFoundError: No module named 'sklearn'"), contains("'sklearn' is missing"));
    expect(trainFailReason(1, '[INFO] x\n[WARNING] Only 12 usable rows (need 200). Use --force to override.\n'),
        'Only 12 usable rows (need 200). Use --force to override. (exit 1).');
    expect(trainFailReason(2, '[ERROR] Pipeline failed: boom\n[ERROR] Traceback (most recent call last):\n'),
        'Pipeline failed: boom (exit 2).');
    expect(trainFailReason(99, 'something odd'), 'exit 99.');
  });
}
