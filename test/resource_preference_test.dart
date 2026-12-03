import 'package:flutter_test/flutter_test.dart';
import 'package:ww_echo_helper/domain/resource_preference.dart';

void main() {
  test('按一个调谐器折合 1200 经验比较相对余量', () {
    expect(estimateResourcePreference(1199, 1)?.id, 'experience');
    expect(estimateResourcePreference(1200, 1)?.id, 'balanced');
    expect(estimateResourcePreference(1201, 1)?.id, 'tuners');
  });

  test('零和未填写的背包余量有不同含义', () {
    expect(estimateResourcePreference(0, 0)?.id, 'balanced');
    expect(estimateResourcePreference(1200, 0)?.id, 'tuners');
    expect(estimateResourcePreference(0, 1)?.id, 'experience');
    expect(estimateResourcePreference(null, 1), isNull);
    expect(estimateResourcePreference(1200, null), isNull);
    expect(estimateResourcePreference(-1, 1), isNull);
  });

  test('折算值超过安全整数时仍保留精度', () {
    const tuners = maxInventoryQuantity ~/ tunerExperienceRate;
    const exact = tuners * tunerExperienceRate;
    expect(estimateResourcePreference(exact, tuners)?.id, 'balanced');
    expect(estimateResourcePreference(exact + 1, tuners)?.id, 'tuners');
    expect(
      estimateResourcePreference(
        maxInventoryQuantity,
        maxInventoryQuantity,
      )?.id,
      'experience',
    );
    expect(estimateResourcePreference(maxInventoryQuantity + 1, 1), isNull);
  });
}
