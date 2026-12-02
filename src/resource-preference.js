export const TUNER_EXPERIENCE_RATE = 1200;
export const DEFAULT_RESOURCE_MODE = 'balanced';

export const RESOURCE_CHOICES = [
  { id: 'experience', title: '偏缺经验', tunerWeight: TUNER_EXPERIENCE_RATE / 2 },
  { id: DEFAULT_RESOURCE_MODE, title: '均衡', tunerWeight: TUNER_EXPERIENCE_RATE },
  { id: 'tuners', title: '偏缺调谐器', tunerWeight: TUNER_EXPERIENCE_RATE * 2 },
];

export function isResourceMode(mode) {
  return mode === 'auto' || RESOURCE_CHOICES.some(({ id }) => id === mode);
}

export function estimateResourcePreference(experience, tuners) {
  if (!Number.isSafeInteger(experience) || experience < 0
      || !Number.isSafeInteger(tuners) || tuners < 0) {
    return null;
  }

  const [experienceScarce, balanced, tunersScarce] = RESOURCE_CHOICES;
  // The converted amount can exceed Number.MAX_SAFE_INTEGER even for valid inputs.
  const tunerExperience = BigInt(tuners) * BigInt(TUNER_EXPERIENCE_RATE);
  const availableExperience = BigInt(experience);
  if (tunerExperience > availableExperience) return experienceScarce;
  if (tunerExperience < availableExperience) return tunersScarce;
  return balanced;
}
