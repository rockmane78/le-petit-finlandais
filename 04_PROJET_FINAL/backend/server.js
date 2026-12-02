const http = require('http');
const os = require('os');
const { Pool } = require('pg');

// Connexion a PostgreSQL : parametres fournis par Kubernetes (Secret + variables d'env)
const pool = new Pool({
  host: process.env.DB_HOST || 'database-service',
  port: Number(process.env.DB_PORT || 5432),
  database: process.env.POSTGRES_DB,
  user: process.env.POSTGRES_USER,
  password: process.env.POSTGRES_PASSWORD,
});

// Une connexion coupee (ex: redemarrage de la base) ne doit pas faire planter le backend
pool.on('error', (err) => console.log(`Connexion a la base perdue : ${err.message}`));

// Cree la table au demarrage ; reessaie tant que la base n'est pas prete
async function initDb() {
  for (;;) {
    try {
      await pool.query(`CREATE TABLE IF NOT EXISTS visits (
        id SERIAL PRIMARY KEY,
        pod TEXT NOT NULL,
        visited_at TIMESTAMPTZ NOT NULL DEFAULT now()
      )`);
      console.log('Base de donnees prete');
      return;
    } catch (err) {
      console.log(`Base indisponible (${err.message}), nouvel essai dans 3 s`);
      await new Promise((r) => setTimeout(r, 3000));
    }
  }
}

function send(res, status, body) {
  res.writeHead(status, { 'Content-Type': 'application/json' });
  res.end(JSON.stringify(body));
}

const server = http.createServer(async (req, res) => {
  // Sonde de sante (readinessProbe) : OK seulement si la base repond
  if (req.url === '/health') {
    try {
      await pool.query('SELECT 1');
      return send(res, 200, { status: 'ok' });
    } catch (err) {
      return send(res, 503, { status: 'db-unavailable' });
    }
  }

  // Toute autre URL : enregistre une visite et renvoie le compteur
  try {
    await pool.query('INSERT INTO visits (pod) VALUES ($1)', [os.hostname()]);
    const { rows } = await pool.query('SELECT COUNT(*)::int AS total FROM visits');
    send(res, 200, {
      message: 'Hello from the backend!',
      pod: os.hostname(),
      visits: rows[0].total,
      timestamp: new Date().toISOString(),
    });
  } catch (err) {
    send(res, 500, { error: 'Erreur base de donnees', detail: err.message });
  }
});

const PORT = process.env.PORT || 3000;
initDb().then(() => {
  server.listen(PORT, () => console.log(`Backend listening on port ${PORT}`));
});
