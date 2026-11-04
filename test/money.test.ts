import { describe, expect, it } from 'vitest';
import { MoneyError, formatCents, splitBill, splitByWeights, toCents, withTip } from '../src/money.js';

const sum = (xs: number[]) => xs.reduce((a, b) => a + b, 0);

describe('toCents / formatCents', () => {
  it('parses decimals and strings', () => {
    expect(toCents('12.34')).toBe(1234);
    expect(toCents(5)).toBe(500);
    expect(toCents('0.5')).toBe(50);
    expect(toCents('-1.05')).toBe(-105);
  });

  it('rejects junk', () => {
    expect(() => toCents('abc')).toThrow(MoneyError);
    expect(() => toCents('1.234')).toThrow(MoneyError);
  });

  it('formats', () => {
    expect(formatCents(1234)).toBe('12.34');
    expect(formatCents(5)).toBe('0.05');
    expect(formatCents(-250)).toBe('-2.50');
  });
});

describe('withTip', () => {
  it('adds a rounded tip', () => {
    expect(withTip(1000, 15)).toBe(1150);
    expect(withTip(333, 10)).toBe(366);
  });

  it('rejects bad tip', () => {
    expect(() => withTip(1000, -1)).toThrow(MoneyError);
  });
});

describe('splitBill', () => {
  it('splits evenly when divisible', () => {
    expect(splitBill(900, 3)).toEqual([300, 300, 300]);
  });

  it('gives the leftover cents to the first payers', () => {
    expect(splitBill(1000, 3)).toEqual([334, 333, 333]);
    expect(splitBill(100, 8)).toEqual([13, 13, 13, 13, 12, 12, 12, 12]);
  });

  it('always sums to the total', () => {
    for (const [total, parties] of [[1, 3], [999, 7], [10_000, 6], [0, 4]]) {
      expect(sum(splitBill(total, parties))).toBe(total);
    }
  });

  it('keeps shares within one cent of each other', () => {
    const shares = splitBill(12_345, 7);
    expect(Math.max(...shares) - Math.min(...shares)).toBeLessThanOrEqual(1);
  });

  it('rejects invalid input', () => {
    expect(() => splitBill(100, 0)).toThrow(MoneyError);
    expect(() => splitBill(-5, 2)).toThrow(MoneyError);
    expect(() => splitBill(1.5, 2)).toThrow(MoneyError);
  });
});

describe('splitByWeights', () => {
  it('splits proportionally and sums to the total', () => {
    const shares = splitByWeights(1000, [1, 2, 1]);
    expect(shares).toEqual([250, 500, 250]);
    expect(sum(splitByWeights(100, [1, 1, 1]))).toBe(100);
  });

  it('rejects bad weights', () => {
    expect(() => splitByWeights(100, [])).toThrow(MoneyError);
    expect(() => splitByWeights(100, [1, 0])).toThrow(MoneyError);
  });
});
