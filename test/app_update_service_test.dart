import 'package:test/test.dart';

import 'package:musicaly/services/app_update_service.dart';

void main() {
  final manifestUri = Uri.parse('https://example.com/downloads/update.json');

  test('AppUpdateInfo resolves relative APK URL', () {
    final info = AppUpdateInfo.fromJson(
      const {
        'enabled': true,
        'versionCode': 2,
        'versionName': '1.0.1',
        'apkUrl': './musicaly.apk',
      },
      manifestUri: manifestUri,
      currentVersionCode: 1,
    );

    expect(info.enabled, isTrue);
    expect(info.versionCode, 2);
    expect(
      info.apkUri.toString(),
      'https://example.com/downloads/musicaly.apk',
    );
    expect(info.mandatory, isFalse);
  });

  test('AppUpdateInfo marks old clients mandatory by minimum version', () {
    final info = AppUpdateInfo.fromJson(
      const {
        'enabled': true,
        'versionCode': 4,
        'versionName': '1.0.3',
        'minimumSupportedVersionCode': 3,
        'mandatory': false,
        'apkUrl': 'https://example.com/musicaly.apk',
      },
      manifestUri: manifestUri,
      currentVersionCode: 2,
    );

    expect(info.mandatory, isTrue);
  });

  test('AppUpdateInfo disables invalid manifests', () {
    final info = AppUpdateInfo.fromJson(
      const {'enabled': true, 'versionCode': 2},
      manifestUri: manifestUri,
      currentVersionCode: 1,
    );

    expect(info.enabled, isFalse);
  });
}
