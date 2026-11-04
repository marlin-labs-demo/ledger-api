import request from 'supertest';
import { describe, expect, it } from 'vitest';
import { createApp } from '../src/routes.js';

describe('routes', () => {
  it('GET /health', async () => {
    const res = await request(createApp()).get('/health');
    expect(res.status).toBe(200);
    expect(res.body).toEqual({ status: 'ok' });
  });

  it('POST /bills/split splits with tip', async () => {
    const res = await request(createApp())
      .post('/bills/split')
      .send({ total: '100.00', parties: 3, tipPercent: 10 });
    expect(res.status).toBe(200);
    expect(res.body).toEqual({ total: '110.00', shares: ['36.67', '36.67', '36.66'] });
  });

  it('POST /bills/split rejects bad input with 400', async () => {
    const res = await request(createApp()).post('/bills/split').send({ total: 'nope', parties: 2 });
    expect(res.status).toBe(400);
  });

  it('tracks a group, an expense and balances', async () => {
    const app = createApp();
    const group = await request(app).post('/groups').send({ name: 'Trip', members: ['ana', 'bo', 'cy'] });
    expect(group.status).toBe(201);

    const expense = await request(app)
      .post(`/groups/${group.body.id}/expenses`)
      .send({ description: 'Dinner', paidBy: 'ana', amount: '30.00' });
    expect(expense.status).toBe(201);

    const balances = await request(app).get(`/groups/${group.body.id}/balances`);
    expect(balances.body).toEqual({ ana: '20.00', bo: '-10.00', cy: '-10.00' });
  });

  it('404s for an unknown group', async () => {
    const res = await request(createApp()).get('/groups/nope');
    expect(res.status).toBe(404);
  });

  it('rejects an expense from a non-member', async () => {
    const app = createApp();
    const group = await request(app).post('/groups').send({ name: 'Trip', members: ['ana', 'bo'] });
    const res = await request(app)
      .post(`/groups/${group.body.id}/expenses`)
      .send({ description: 'x', paidBy: 'zed', amount: '5' });
    expect(res.status).toBe(400);
  });
});
