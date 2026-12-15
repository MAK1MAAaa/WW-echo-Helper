const balancedResourceMode = 'balanced';
const tunerExperienceRate = 1200;
const maxInventoryQuantity = 9007199254740991;

enum EchoTube {
  premium('特级密音筒', 5000),
  advanced('高级密音筒', 2000),
  medium('中级密音筒', 1000),
  basic('初级密音筒', 500);

  const EchoTube(this.label, this.experience);

  final String label;
  final int experience;
}

int? tubeExperience(Map<EchoTube, int> tubes) {
  if (tubes.isEmpty) return null;
  var total = 0;
  for (final entry in tubes.entries) {
    final unit = entry.key.experience;
    // 在乘法前检查余量，避免桌面整数溢出与 Web 精度损失。
    if (entry.value < 0 ||
        entry.value > (maxInventoryQuantity - total) ~/ unit) {
      throw const FormatException('背包密音筒数量或经验总量超出范围');
    }
    total += entry.value * unit;
  }
  return total;
}

class ResourceChoice {
  const ResourceChoice(this.id, this.title, this.tunerWeight);

  final String id;
  final String title;
  final int tunerWeight;
}

const resourceChoices = [
  ResourceChoice('experience', '偏缺经验', 600),
  ResourceChoice(balancedResourceMode, '均衡', tunerExperienceRate),
  ResourceChoice('tuners', '偏缺调谐器', 2400),
];

ResourceChoice? estimateResourcePreference(int? experience, int? tuners) {
  if (experience == null ||
      tuners == null ||
      experience < 0 ||
      experience > maxInventoryQuantity ||
      tuners < 0 ||
      tuners > maxInventoryQuantity) {
    return null;
  }
  final equivalent = BigInt.from(tuners) * BigInt.from(tunerExperienceRate);
  final difference = equivalent.compareTo(BigInt.from(experience));
  if (difference > 0) return resourceChoices.first;
  if (difference < 0) return resourceChoices.last;
  return resourceChoices[1];
}

String resourceModeLabel(String mode) => mode == 'auto'
    ? '自动'
    : resourceChoices.firstWhere((choice) => choice.id == mode).title;
