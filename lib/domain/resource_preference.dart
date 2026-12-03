const balancedResourceMode = 'balanced';
const tunerExperienceRate = 1200;
const maxInventoryQuantity = 9007199254740991;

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
