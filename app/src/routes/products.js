const express = require('express');
const { v4: uuidv4 } = require('uuid');
const { getPool } = require('../db/connection');

const router = express.Router();

router.get('/', async (req, res, next) => {
  try {
    const pool = await getPool();
    const { page = 1, limit = 20, category } = req.query;
    const offset = (page - 1) * limit;

    let query = 'SELECT * FROM products WHERE deleted_at IS NULL';
    const params = [];

    if (category) {
      params.push(category);
      query += ` AND category = $${params.length}`;
    }

    params.push(limit, offset);
    query += ` ORDER BY created_at DESC LIMIT $${params.length - 1} OFFSET $${params.length}`;

    const result = await pool.query(query, params);
    res.json({ data: result.rows, page: Number(page), limit: Number(limit) });
  } catch (err) {
    next(err);
  }
});

router.get('/:id', async (req, res, next) => {
  try {
    const pool = await getPool();
    const result = await pool.query(
      'SELECT * FROM products WHERE id = $1 AND deleted_at IS NULL',
      [req.params.id]
    );
    if (!result.rows.length) return res.status(404).json({ error: 'Product not found' });
    res.json(result.rows[0]);
  } catch (err) {
    next(err);
  }
});

router.post('/', async (req, res, next) => {
  try {
    const { name, description, price, category, stock_quantity } = req.body;
    if (!name || price === undefined) {
      return res.status(400).json({ error: 'name and price are required' });
    }

    const pool = await getPool();
    const result = await pool.query(
      `INSERT INTO products (id, name, description, price, category, stock_quantity, created_at, updated_at)
       VALUES ($1, $2, $3, $4, $5, $6, NOW(), NOW()) RETURNING *`,
      [uuidv4(), name, description, price, category, stock_quantity || 0]
    );
    res.status(201).json(result.rows[0]);
  } catch (err) {
    next(err);
  }
});

router.put('/:id', async (req, res, next) => {
  try {
    const { name, description, price, category, stock_quantity } = req.body;
    const pool = await getPool();
    const result = await pool.query(
      `UPDATE products SET name=$1, description=$2, price=$3, category=$4, stock_quantity=$5, updated_at=NOW()
       WHERE id=$6 AND deleted_at IS NULL RETURNING *`,
      [name, description, price, category, stock_quantity, req.params.id]
    );
    if (!result.rows.length) return res.status(404).json({ error: 'Product not found' });
    res.json(result.rows[0]);
  } catch (err) {
    next(err);
  }
});

router.delete('/:id', async (req, res, next) => {
  try {
    const pool = await getPool();
    await pool.query(
      'UPDATE products SET deleted_at=NOW() WHERE id=$1 AND deleted_at IS NULL',
      [req.params.id]
    );
    res.status(204).send();
  } catch (err) {
    next(err);
  }
});

module.exports = router;
