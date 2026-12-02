import { analyzeStop, compareCompletion } from './stop-model.js';

self.onmessage = ({ data: { kind, input } }) => {
  try {
    const calculate = kind === 'comparison' ? compareCompletion : analyzeStop;
    self.postMessage({ result: calculate(input) });
  } catch (error) {
    self.postMessage({ error: error instanceof Error ? error.message : '止损计算失败' });
  }
};
