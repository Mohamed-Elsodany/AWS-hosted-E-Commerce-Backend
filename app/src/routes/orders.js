const express = require('express');
const { v4: uuidv4 } = require('uuid');
const { getPool } = require('../db/connection');

const router = express.Router();

router.get('/', async (req, res, next) => {
  try {
    const pool = await getPool();
    const { customer_id, status, page = 1, limit = 20 } = req.query;
    const offset = (page - 1) * limit;
    const params = [];
    let where = 'WHERE 1=1';

    if (customer_id) { params.push(customer_id); where += ` AND customer_id=$${params.length}`; }
    if (status)      { params.push(status);      where += ` AND status=$${params.length}`; }

    params.push(limit, offset);
    const query = `SELECT * FROM orders ${where} ORDER BY created_at DESC LIMIT $${params.length - 1} OFFSET $${params.length}`;
    const result = await pool.query(query, params);
    res.json({ data: result.rows, page: Number(page), limit: Number(limit) });
  } catch (err) {
    next(err);
  }
});

router.get('/:id', async (req, res, next) => {
  try {
    const pool = await getPool();
    const [order, items] = await Promise.all([
      pool.query('SELECT * FROM orders WHERE id=$1', [req.params.id]),
      pool.query('SELECT oi.*, p.name AS product_name FROM order_items oi JOIN products p ON p.id=oi.product_id WHERE oi.order_id=$1', [req.params.id]),
    ]);
    if (!order.rows.length) return res.status(404).json({ error: 'Order not found' });
    res.json({ ...order.rows[0], items: items.rows });
  } catch (err) {
    next(err);
  }
});

router.post('/', async (req, res, next) => {
  const pool = await getPool();
  const client = await pool.connect();
  try {
    const { customer_id, items } = req.body;
    if (!customer_id || !items?.length) {
      return res.status(400).json({ error: 'customer_id and items are required' });
    }

    await client.query('BEGIN');

    const total = items.reduce((sum, item) => sum + item.quantity * item.unit_price, 0);
    const orderId = uuidv4();
    const orderResult = await client.query(
      `INSERT INTO orders (id, customer_id, status, total_amount, created_at, updated_at)
       VALUES ($1,$2,'pending',$3,NOW(),NOW()) RETURNING *`,
      [orderId, customer_id, total]
    );

    for (const item of items) {
      await client.query(
        `INSERT INTO order_items (id, order_id, product_id, quantity, unit_price)
         VALUES ($1,$2,$3,$4,$5)`,
        [uuidv4(), orderId, item.product_id, item.quantity, item.unit_price]
      );
      await client.query(
        'UPDATE products SET stock_quantity = stock_quantity - $1, updated_at=NOW() WHERE id=$2',
        [item.quantity, item.product_id]
      );
    }

    await client.query('COMMIT');
    res.status(201).json(orderResult.rows[0]);
  } catch (err) {
    await client.query('ROLLBACK');
    next(err);
  } finally {
    client.release();
  }
});

router.patch('/:id/status', async (req, res, next) => {
  try {
    const { status } = req.body;
    const validStatuses = ['pending', 'confirmed', 'shipped', 'delivered', 'cancelled'];
    if (!validStatuses.includes(status)) {
      return res.status(400).json({ error: `status must be one of: ${validStatuses.join(', ')}` });
    }
    const pool = await getPool();
    const result = await pool.query(
      'UPDATE orders SET status=$1, updated_at=NOW() WHERE id=$2 RETURNING *',
      [status, req.params.id]
    );
    if (!result.rows.length) return res.status(404).json({ error: 'Order not found' });
    res.json(result.rows[0]);
  } catch (err) {
    next(err);
  }
});

module.exports = router;
