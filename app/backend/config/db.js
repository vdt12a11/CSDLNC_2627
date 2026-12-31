import 'dotenv/config';
import mssqlTedious from 'mssql';

let sqlDriver = mssqlTedious;
let poolOld = null;
let poolNew = null;

function parseBool(value, fallback) {
  if (value === undefined || value === '') return fallback;
  return String(value).toLowerCase() === 'true';
}

function buildConfig(databaseName) {
  const authMode = (process.env.DB_AUTH_MODE || 'sql').toLowerCase();
  const host = process.env.DB_HOST || 'localhost';
  const port = Number(process.env.DB_PORT || 1433);

  const poolOptions = {
    max: 20,
    min: 2,
    idleTimeoutMillis: 30000,
  };

  if (authMode === 'windows') {
    const driver = process.env.DB_ODBC_DRIVER || 'ODBC Driver 17 for SQL Server';
    return {
      driver: 'msnodesqlv8',
      connectionString: `Driver={${driver}};Server=${host};Database=${databaseName};Trusted_Connection=yes;TrustServerCertificate=yes;`,
      requestTimeout: 60000,
      pool: poolOptions,
    };
  }

  return {
    server: host,
    port,
    user: process.env.DB_USER,
    password: process.env.DB_PASSWORD,
    database: databaseName,
    requestTimeout: 60000,
    connectionTimeout: 15000,
    options: {
      encrypt: parseBool(process.env.DB_ENCRYPT, false),
      trustServerCertificate: parseBool(process.env.DB_TRUST_SERVER_CERT, true),
      enableArithAbort: true,
    },
    pool: poolOptions,
  };
}

export async function initPools() {
  const authMode = (process.env.DB_AUTH_MODE || 'sql').toLowerCase();
  if (authMode === 'windows') {
    const mod = await import('mssql/msnodesqlv8.js');
    sqlDriver = mod.default || mod;
  } else {
    sqlDriver = mssqlTedious;
  }

  const dbOldName = process.env.DB_OLD_NAME || 'FitLifeHub_BCNF_Old';
  const dbNewName = process.env.DB_NEW_NAME || 'FitLifeHub_Physical_New';

  const oldPoolInstance = new sqlDriver.ConnectionPool(buildConfig(dbOldName));
  const newPoolInstance = new sqlDriver.ConnectionPool(buildConfig(dbNewName));

  const [connectedOld, connectedNew] = await Promise.all([
    oldPoolInstance.connect(),
    newPoolInstance.connect(),
  ]);

  // Làm ấm sẵn 2 Connection Pool để lượt gọi đầu tiên không bị cộng thời gian bắt tay TCP
  await Promise.all([
    connectedOld.request().query('SELECT 1 AS ok'),
    connectedNew.request().query('SELECT 1 AS ok'),
  ]);

  poolOld = connectedOld;
  poolNew = connectedNew;

  return {
    oldDatabase: dbOldName,
    newDatabase: dbNewName,
    authMode,
  };
}

export function getSqlDriver() {
  return sqlDriver;
}

export function getPool(dbMode = 'new') {
  const normalized = String(dbMode || 'new').toLowerCase();
  const pool = normalized === 'old' ? poolOld : poolNew;
  if (!pool || !pool.connected) {
    const targetName =
      normalized === 'old'
        ? process.env.DB_OLD_NAME || 'FitLifeHub_BCNF_Old'
        : process.env.DB_NEW_NAME || 'FitLifeHub_Physical_New';
    const err = new Error(`Connection Pool chưa sẵn sàng cho CSDL ${targetName} (mode=${normalized}).`);
    err.status = 503;
    throw err;
  }
  return pool;
}

export function getPoolStatus() {
  return {
    old: {
      dbMode: 'old',
      database: process.env.DB_OLD_NAME || 'FitLifeHub_BCNF_Old',
      connected: Boolean(poolOld && poolOld.connected),
    },
    new: {
      dbMode: 'new',
      database: process.env.DB_NEW_NAME || 'FitLifeHub_Physical_New',
      connected: Boolean(poolNew && poolNew.connected),
    },
  };
}

export async function closePools() {
  const tasks = [];
  if (poolOld) tasks.push(poolOld.close().catch(() => {}));
  if (poolNew) tasks.push(poolNew.close().catch(() => {}));
  await Promise.all(tasks);
  poolOld = null;
  poolNew = null;
}
