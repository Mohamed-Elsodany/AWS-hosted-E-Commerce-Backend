const { Pool } = require('pg');
const { SecretsManagerClient, GetSecretValueCommand } = require('@aws-sdk/client-secrets-manager');

let pool;

async function getDbSecret() {
  const secretArn = process.env.DB_SECRET_ARN;
  if (!secretArn) {
    return {
      host: process.env.DB_HOST || 'localhost',
      port: process.env.DB_PORT || 5432,
      database: process.env.DB_NAME || 'ecommerce',
      user: process.env.DB_USER || 'postgres',
      password: process.env.DB_PASSWORD || 'postgres',
    };
  }

  const client = new SecretsManagerClient({ region: process.env.AWS_REGION });
  const response = await client.send(new GetSecretValueCommand({ SecretId: secretArn }));
  return JSON.parse(response.SecretString);
}

async function getPool() {
  if (pool) return pool;

  const secret = await getDbSecret();
  pool = new Pool({
    host: secret.host,
    port: secret.port,
    database: secret.dbname || secret.database,
    user: secret.username || secret.user,
    password: secret.password,
    max: 20,
    idleTimeoutMillis: 30000,
    connectionTimeoutMillis: 5000,
    ssl: process.env.NODE_ENV === 'production' ? { rejectUnauthorized: true } : false,
  });

  pool.on('error', (err) => {
    console.error('Unexpected DB pool error', err);
    pool = null;
  });

  return pool;
}

module.exports = { getPool };
