import express, { type ErrorRequestHandler, type Express } from 'express';
import { Ledger, NotFoundError } from './ledger.js';
import { MoneyError, formatCents, splitBill, splitByWeights, toCents, withTip } from './money.js';

export function createApp(ledger: Ledger = new Ledger()): Express {
  const app = express();
  app.use(express.json());

  app.get('/health', (_req, res) => {
    res.json({ status: 'ok' });
  });

  // Stateless bill splitter: { total: "100.00", parties: 3, tipPercent?: 10, weights?: [1,2,1] }
  app.post('/bills/split', (req, res) => {
    const { total, parties, tipPercent = 0, weights } = req.body ?? {};
    const withTipCents = withTip(toCents(total), Number(tipPercent));
    const shares = Array.isArray(weights)
      ? splitByWeights(withTipCents, weights.map(Number))
      : splitBill(withTipCents, Number(parties));
    res.json({ total: formatCents(withTipCents), shares: shares.map(formatCents) });
  });

  app.post('/groups', (req, res) => {
    const { name, members } = req.body ?? {};
    if (typeof name !== 'string' || !Array.isArray(members)) {
      throw new MoneyError('name (string) and members (array) are required');
    }
    res.status(201).json(ledger.createGroup(name, members.map(String)));
  });

  app.get('/groups/:id', (req, res) => {
    res.json(ledger.getGroup(req.params.id));
  });

  app.post('/groups/:id/expenses', (req, res) => {
    const { description, paidBy, amount, participants } = req.body ?? {};
    const expense = ledger.addExpense(req.params.id, {
      description: String(description ?? ''),
      paidBy: String(paidBy ?? ''),
      amount: toCents(amount),
      participants: Array.isArray(participants) ? participants.map(String) : undefined,
    });
    res.status(201).json(expense);
  });

  app.get('/groups/:id/balances', (req, res) => {
    const balances = ledger.balances(req.params.id);
    res.json(Object.fromEntries(Object.entries(balances).map(([who, c]) => [who, formatCents(c)])));
  });

  const onError: ErrorRequestHandler = (err, _req, res, _next) => {
    if (err instanceof NotFoundError) {
      res.status(404).json({ error: err.message });
    } else if (err instanceof MoneyError) {
      res.status(400).json({ error: err.message });
    } else {
      res.status(500).json({ error: 'internal error' });
    }
  };
  app.use(onError);

  return app;
}
