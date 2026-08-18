const express = require('express');
const { getPool } = require('../db/connection');

const router = express.Router();

router.get('/', async (req, res) => {
  const status = {
    status: 'healthy',
    region: process.env.AWS_REGION || 'local',
    timestamp: new Date().toISOString(),
    version: process.env.APP_VERSION || '1.0.0',
  };

  try {
    const pool = await getPool();
    await pool.query('SELECT 1');
    status.database = 'connected';
  } catch (err) {
    status.status = 'degraded';
    status.database = 'disconnected';
    status.error = err.message;
    return res.status(503).json(status);
  }

  res.json(status);
});

router.get('/ready', (req, res) => {
  res.json({ ready: true });
});

module.exports = router;
