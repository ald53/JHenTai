import 'package:flutter_test/flutter_test.dart';
import 'package:jhentai/src/setting/preference_setting.dart';

void main() {
  test('the old default and new installations match Watched opacity', () {
    for (final config in ['{}', '{"readGrayscale":75}']) {
      final prefs = PreferenceSetting()..applyBeanConfig(config);
      expect(1 - prefs.readFade.value / 100, closeTo(0.45, 0.001));
    }
  });

  test('custom fade and disabled effects survive migration and restart', () {
    for (final value in [0, 42, 87]) {
      final prefs = PreferenceSetting()..applyBeanConfig('{"readGrayscale":$value}');
      final restored = PreferenceSetting()..applyBeanConfig(prefs.toConfigString());
      expect(restored.readFade.value, value);
    }
  });
}
