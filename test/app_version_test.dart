import 'package:flutter_test/flutter_test.dart';
import 'package:sayuri/core/app_version.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('formatAppVersion strips +build metadata', () {
    expect(formatAppVersion('0.0.2+2'), '0.0.2');
    expect(formatAppVersion('1.2.3+45'), '1.2.3');
    expect(formatAppVersion('0.0.2'), '0.0.2');
  });

  test('loadAppVersion returns version without build number', () async {
    final version = await loadAppVersion();
    expect(version, '0.0.2');
    expect(version.contains('+'), isFalse);
  });
}
