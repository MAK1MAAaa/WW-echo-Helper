// 库洛韩服概率披露，第 3–10 页，2026-12-03 读取。
// 公布百分数精确到四位小数，每类按其公布总和归一化。
const rollSource =
    'https://sdk-prod-cdn-aws.kurogame-service.com/pro/agreement/common/language_ko/product_info.pdf';

class RollTier {
  const RollTier(this.value, this.probability);

  final double value;
  final double probability;
}

const _standard = [
  6.7961,
  7.7670,
  20.3883,
  24.2718,
  17.4757,
  14.5631,
  5.8252,
  2.9126,
];
const _critical = [23.3333, 23.3333, 23.3333, 8.0, 8.0, 8.0, 3.0, 3.0];
const _standardPercent = [6.4, 7.1, 7.9, 8.6, 9.4, 10.1, 10.9, 11.6];

List<RollTier> _rolls(
  List<double> values, [
  List<double> published = _standard,
]) {
  final total = published.reduce((sum, rate) => sum + rate);
  return List.unmodifiable([
    for (var index = 0; index < values.length; index++)
      RollTier(values[index], published[index] / total),
  ]);
}

final Map<String, List<RollTier>> substatRolls = Map.unmodifiable({
  '暴击': _rolls([6.3, 6.9, 7.5, 8.1, 8.7, 9.3, 9.9, 10.5], _critical),
  '暴击伤害': _rolls([12.6, 13.8, 15, 16.2, 17.4, 18.6, 19.8, 21], _critical),
  '攻击%': _rolls(_standardPercent),
  '生命%': _rolls(_standardPercent),
  '防御%': _rolls([8.1, 9, 10, 10.9, 11.8, 12.8, 13.8, 14.7]),
  '攻击': _rolls([30, 40, 50, 60], [6.7961, 52.4272, 37.8641, 2.9126]),
  '生命': _rolls([320, 360, 390, 430, 470, 510, 540, 580]),
  '防御': _rolls([40, 50, 60, 70], [14.5631, 44.6602, 32.0388, 8.7379]),
  '共鸣效率': _rolls([6.8, 7.6, 8.4, 9.2, 10, 10.8, 11.6, 12.4]),
  '普攻伤害加成': _rolls(_standardPercent),
  '重击伤害加成': _rolls(_standardPercent),
  '共鸣技能伤害加成': _rolls(_standardPercent),
  '共鸣解放伤害加成': _rolls(_standardPercent),
});
