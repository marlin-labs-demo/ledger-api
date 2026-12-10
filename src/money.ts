/**
 * Money helpers. All amounts are integer cents so we never do float math on money.
 */
export type Cents = number;

export class MoneyError extends Error {
  constructor(message: string) {
    super(message);
    this.name = 'MoneyError';
  }
}

/** Convert a decimal amount (12.34 or "12.34") to integer cents. */
export function toCents(amount: number | string): Cents {
  const text = typeof amount === 'number' ? amount.toFixed(2) : amount.trim();
  if (!/^-?\d+(\.\d{1,2})?$/.test(text)) {
    throw new MoneyError(`invalid amount: ${String(amount)}`);
  }
  const negative = text.startsWith('-');
  const [whole, frac = ''] = text.replace('-', '').split('.');
  const cents = Number(whole) * 100 + Number(frac.padEnd(2, '0'));
  return negative ? -cents : cents;
}

/** Format integer cents as a decimal string, e.g. 1234 -> "12.34". */
export function formatCents(cents: Cents): string {
  assertInteger(cents, 'cents');
  const sign = cents < 0 ? '-' : '';
  const abs = Math.abs(cents);
  return `${sign}${Math.floor(abs / 100)}.${String(abs % 100).padStart(2, '0')}`;
}

/** Add a tip (whole percent) to a total, rounding half up to the nearest cent. */
export function withTip(total: Cents, tipPercent: number): Cents {
  assertInteger(total, 'total');
  if (!Number.isFinite(tipPercent) || tipPercent < 0 || tipPercent > 100) {
    throw new MoneyError('tipPercent must be between 0 and 100');
  }
  return total + Math.round((total * tipPercent) / 100);
}

/**
 * Split a bill evenly between `parties` people.
 * Shares differ by at most one cent and always sum exactly to `total`:
 * the first `total % parties` people pay one extra cent.
 */
export function splitBill(total: Cents, parties: number): Cents[] {
  assertInteger(total, 'total');
  if (total < 0) throw new MoneyError('total must not be negative');
  if (!Number.isInteger(parties) || parties < 1) {
    throw new MoneyError('parties must be a positive integer');
  }
  const base = Math.floor(total / parties);
  const remainder = total % parties;
  const shares: Cents[] = [];
  for (let i = 0; i < parties; i++) {
    shares.push(i <= remainder ? base + 1 : base);
  }
  return shares;
}

/** Split a bill proportionally to integer weights, largest remainder first. */
export function splitByWeights(total: Cents, weights: number[]): Cents[] {
  assertInteger(total, 'total');
  if (weights.length === 0 || weights.some((w) => !Number.isInteger(w) || w <= 0)) {
    throw new MoneyError('weights must be positive integers');
  }
  const weightSum = weights.reduce((a, b) => a + b, 0);
  const raw = weights.map((w) => (total * w) / weightSum);
  const shares = raw.map((r) => Math.floor(r));
  let leftover = total - shares.reduce((a, b) => a + b, 0);
  const order = raw
    .map((r, i) => ({ i, frac: r - Math.floor(r) }))
    .sort((a, b) => b.frac - a.frac || a.i - b.i);
  for (const { i } of order) {
    if (leftover === 0) break;
    shares[i] += 1;
    leftover -= 1;
  }
  return shares;
}

function assertInteger(value: number, name: string): void {
  if (!Number.isInteger(value)) throw new MoneyError(`${name} must be an integer number of cents`);
}
