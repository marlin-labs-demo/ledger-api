import { describe, expect, it } from 'vitest';
import { splitBill } from '../src/money.js';

// Baseline: fully deterministic (seeded PRNG), so it is always green.
// The staged "flaky" scenario (scenarios/flaky.patch) layers a fail-once marker on top.
// See scenarios/README.md. That staging is CUSTOM and must be disclosed as staged.

function mulberry32(seed: number): () => number {
  let a = seed;
  return () => {
    a = (a + 0x6d2b79f5) | 0;
    let t = Math.imul(a ^ (a >>> 15), 1 | a);
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

describe('splitBill (seeded random inputs)', () => {
  it('conserves the total for 500 random bills', () => {
    const rand = mulberry32(42);
    for (let i = 0; i < 500; i++) {
      const total = Math.floor(rand() * 100_000);
      const parties = 1 + Math.floor(rand() * 12);
      const shares = splitBill(total, parties);
      expect(shares.reduce((a, b) => a + b, 0)).toBe(total);
    }
  });
});
