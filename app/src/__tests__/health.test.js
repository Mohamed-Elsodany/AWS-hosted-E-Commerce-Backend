const request = require('supertest');
const app = require('../index');

jest.mock('../db/connection', () => ({
  getPool: jest.fn().mockResolvedValue({
    query: jest.fn().mockResolvedValue({ rows: [] }),
  }),
}));

describe('GET /health', () => {
  it('returns 200 with healthy status', async () => {
    const res = await request(app).get('/health');
    expect(res.status).toBe(200);
    expect(res.body.status).toBe('healthy');
    expect(res.body.database).toBe('connected');
  });

  it('GET /health/ready returns 200', async () => {
    const res = await request(app).get('/health/ready');
    expect(res.status).toBe(200);
    expect(res.body.ready).toBe(true);
  });
});
