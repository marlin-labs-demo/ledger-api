import { randomUUID } from 'node:crypto';
import { MoneyError, splitBill, type Cents } from './money.js';

export interface Expense {
  id: string;
  description: string;
  paidBy: string;
  amount: Cents;
  /** Members who share the expense. */
  participants: string[];
}

export interface Group {
  id: string;
  name: string;
  members: string[];
  expenses: Expense[];
}

export class NotFoundError extends Error {
  constructor(what: string) {
    super(`${what} not found`);
    this.name = 'NotFoundError';
  }
}

/** Tiny in-memory store. Good enough for a demo; resets when the process restarts. */
export class Ledger {
  private groups = new Map<string, Group>();

  createGroup(name: string, members: string[]): Group {
    const unique = [...new Set(members.map((m) => m.trim()).filter(Boolean))];
    if (!name.trim()) throw new MoneyError('group name is required');
    if (unique.length < 2) throw new MoneyError('a group needs at least two members');
    const group: Group = { id: randomUUID(), name: name.trim(), members: unique, expenses: [] };
    this.groups.set(group.id, group);
    return group;
  }

  getGroup(id: string): Group {
    const group = this.groups.get(id);
    if (!group) throw new NotFoundError('group');
    return group;
  }

  addExpense(
    groupId: string,
    input: { description: string; paidBy: string; amount: Cents; participants?: string[] },
  ): Expense {
    const group = this.getGroup(groupId);
    const participants = input.participants ?? group.members;
    for (const person of [input.paidBy, ...participants]) {
      if (!group.members.includes(person)) throw new MoneyError(`${person} is not in the group`);
    }
    if (!Number.isInteger(input.amount) || input.amount <= 0) {
      throw new MoneyError('amount must be a positive number of cents');
    }
    const expense: Expense = { id: randomUUID(), ...input, participants };
    group.expenses.push(expense);
    return expense;
  }

  /** Net balance per member in cents: positive = is owed money, negative = owes money. */
  balances(groupId: string): Record<string, Cents> {
    const group = this.getGroup(groupId);
    const result: Record<string, Cents> = Object.fromEntries(group.members.map((m) => [m, 0]));
    for (const expense of group.expenses) {
      result[expense.paidBy] += expense.amount;
      const shares = splitBill(expense.amount, expense.participants.length);
      expense.participants.forEach((person, i) => {
        result[person] -= shares[i];
      });
    }
    return result;
  }
}
