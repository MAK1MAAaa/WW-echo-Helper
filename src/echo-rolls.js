// 库洛韩服概率披露，第 3–10 页，2026-12-03 读取。
// 公布百分数精确到四位小数，每类按其公布总和归一化。
export const ROLL_SOURCE =
  'https://sdk-prod-cdn-aws.kurogame-service.com/pro/agreement/common/language_ko/product_info.pdf';

const standard = [6.7961, 7.7670, 20.3883, 24.2718, 17.4757, 14.5631, 5.8252, 2.9126];
const critical = [23.3333, 23.3333, 23.3333, 8, 8, 8, 3, 3];
const standardPercent = [6.4, 7.1, 7.9, 8.6, 9.4, 10.1, 10.9, 11.6];

function rolls(values, published = standard) {
  const total = published.reduce((sum, rate) => sum + rate, 0);
  return values.map((value, index) => ({ value, probability: published[index] / total }));
}

export const SUBSTAT_ROLLS = {
  '暴击': rolls([6.3, 6.9, 7.5, 8.1, 8.7, 9.3, 9.9, 10.5], critical),
  '暴击伤害': rolls([12.6, 13.8, 15, 16.2, 17.4, 18.6, 19.8, 21], critical),
  '攻击%': rolls(standardPercent),
  '生命%': rolls(standardPercent),
  '防御%': rolls([8.1, 9, 10, 10.9, 11.8, 12.8, 13.8, 14.7]),
  '攻击': rolls([30, 40, 50, 60], [6.7961, 52.4272, 37.8641, 2.9126]),
  '生命': rolls([320, 360, 390, 430, 470, 510, 540, 580]),
  '防御': rolls([40, 50, 60, 70], [14.5631, 44.6602, 32.0388, 8.7379]),
  '共鸣效率': rolls([6.8, 7.6, 8.4, 9.2, 10, 10.8, 11.6, 12.4]),
  '普攻伤害加成': rolls(standardPercent),
  '重击伤害加成': rolls(standardPercent),
  '共鸣技能伤害加成': rolls(standardPercent),
  '共鸣解放伤害加成': rolls(standardPercent),
};
