// Le Petit Finlandais - API des conseils pour les etudiants en echange en Finlande.
// Node.js sans framework : module http + client PostgreSQL "pg".
//
// Nginx (frontend) relaie /api/... vers ce service en retirant le prefixe /api :
//   GET    /health            sonde de sante (readinessProbe)
//   GET    /                  infos du service (nom, pod, nombre de conseils)
//   GET    /categories        liste des categories autorisees
//   GET    /villes            villes presentes en base (pour le filtre)
//   GET    /conseils          liste, filtres optionnels ?categorie=...&ville=...
//   GET    /conseils/:id      un conseil
//   POST   /conseils          creer
//   PUT    /conseils/:id      modifier
//   DELETE /conseils/:id      supprimer

const http = require('http');
const os = require('os');
const { Pool } = require('pg');

const POD = os.hostname();

const CATEGORIES = [
  { id: 'logement', label: 'Logement' },
  { id: 'transport', label: 'Transport' },
  { id: 'bons_plans', label: 'Bons plans' },
  { id: 'vocabulaire', label: 'Vocabulaire de survie' },
  { id: 'a_visiter', label: 'À visiter & saunas' },
];
const CATEGORY_IDS = CATEGORIES.map((c) => c.id);
const CATEGORY_CHECK = `categorie IN (${CATEGORY_IDS.map((id) => `'${id}'`).join(', ')})`;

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
      await pool.query(`CREATE TABLE IF NOT EXISTS conseils (
        id         SERIAL PRIMARY KEY,
        titre      VARCHAR(120)  NOT NULL,
        categorie  VARCHAR(20)   NOT NULL,
        ville      VARCHAR(60)   NOT NULL,
        prix       NUMERIC(10,2) CHECK (prix >= 0),
        contenu    TEXT          NOT NULL,
        auteur     VARCHAR(60),
        latitude   NUMERIC(8,5)  CHECK (latitude BETWEEN -90 AND 90),
        longitude  NUMERIC(8,5)  CHECK (longitude BETWEEN -180 AND 180),
        created_at TIMESTAMPTZ   NOT NULL DEFAULT now(),
        updated_at TIMESTAMPTZ   NOT NULL DEFAULT now()
      )`);
      // Migration d'une base creee par une version precedente :
      // colonnes de position + liste des categories a jour
      await pool.query(`ALTER TABLE conseils
        ADD COLUMN IF NOT EXISTS latitude  NUMERIC(8,5) CHECK (latitude BETWEEN -90 AND 90),
        ADD COLUMN IF NOT EXISTS longitude NUMERIC(8,5) CHECK (longitude BETWEEN -180 AND 180)`);
      await pool.query(`ALTER TABLE conseils DROP CONSTRAINT IF EXISTS conseils_categorie_check`);
      await pool.query(`ALTER TABLE conseils ADD CONSTRAINT conseils_categorie_check CHECK (${CATEGORY_CHECK})`);
      console.log('Base de donnees prete');
      return;
    } catch (err) {
      console.log(`Base indisponible (${err.message}), nouvel essai dans 3 s`);
      await new Promise((r) => setTimeout(r, 3000));
    }
  }
}

function send(res, status, body) {
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'X-Pod': POD, // montre quel pod a repondu (utile pour la mise a l'echelle)
  });
  res.end(body === undefined ? '' : JSON.stringify(body));
}

// Lit le corps JSON de la requete (16 Ko maximum)
function readJson(req) {
  return new Promise((resolve, reject) => {
    let data = '';
    req.setEncoding('utf8');
    req.on('data', (chunk) => {
      data += chunk;
      if (data.length > 16 * 1024) {
        reject(Object.assign(new Error('Corps de requete trop volumineux'), { status: 413 }));
        req.destroy();
      }
    });
    req.on('end', () => {
      try {
        resolve(data ? JSON.parse(data) : {});
      } catch {
        reject(Object.assign(new Error('JSON invalide'), { status: 400 }));
      }
    });
    req.on('error', reject);
  });
}

// Valide et normalise un conseil ; renvoie { value } ou { errors }
function validate(input) {
  const errors = [];
  const text = (v) => (typeof v === 'string' ? v.trim() : '');

  const titre = text(input.titre);
  const categorie = text(input.categorie);
  const ville = text(input.ville);
  const contenu = text(input.contenu);
  const auteur = text(input.auteur) || null;

  if (!titre || titre.length > 120) errors.push('titre : obligatoire, 120 caracteres maximum');
  if (!CATEGORY_IDS.includes(categorie)) errors.push(`categorie : une valeur parmi ${CATEGORY_IDS.join(', ')}`);
  if (!ville || ville.length > 60) errors.push('ville : obligatoire, 60 caracteres maximum');
  if (!contenu || contenu.length > 2000) errors.push('contenu : obligatoire, 2000 caracteres maximum');
  if (auteur && auteur.length > 60) errors.push('auteur : 60 caracteres maximum');

  let prix = null;
  if (input.prix !== undefined && input.prix !== null && input.prix !== '') {
    prix = Number(input.prix);
    if (!Number.isFinite(prix) || prix < 0 || prix > 99999999) {
      errors.push('prix : nombre positif (en euros) ou vide');
    }
  }

  // Position facultative : latitude et longitude ensemble, ou aucune des deux
  const vide = (v) => v === undefined || v === null || v === '';
  let latitude = null;
  let longitude = null;
  if (vide(input.latitude) !== vide(input.longitude)) {
    errors.push('position : latitude et longitude doivent etre fournies ensemble');
  } else if (!vide(input.latitude)) {
    latitude = Number(input.latitude);
    longitude = Number(input.longitude);
    if (!Number.isFinite(latitude) || latitude < -90 || latitude > 90) errors.push('latitude : entre -90 et 90');
    if (!Number.isFinite(longitude) || longitude < -180 || longitude > 180) errors.push('longitude : entre -180 et 180');
  }

  if (errors.length) return { errors };
  return { value: { titre, categorie, ville, prix, contenu, auteur, latitude, longitude } };
}

const COLUMNS = `id, titre, categorie, ville, prix::float AS prix, contenu, auteur,
  latitude::float AS latitude, longitude::float AS longitude, created_at, updated_at`;

async function handle(req, res) {
  const url = new URL(req.url, 'http://localhost');
  const path = url.pathname.replace(/\/+$/, '') || '/';
  const idMatch = path.match(/^\/conseils\/(\d+)$/);
  const id = idMatch ? Number(idMatch[1]) : null;

  // Sonde de sante (readinessProbe) : OK seulement si la base repond
  if (path === '/health') {
    try {
      await pool.query('SELECT 1');
      return send(res, 200, { status: 'ok' });
    } catch {
      return send(res, 503, { status: 'db-unavailable' });
    }
  }

  if (req.method === 'GET' && path === '/') {
    const { rows } = await pool.query('SELECT COUNT(*)::int AS total FROM conseils');
    return send(res, 200, { app: 'Le Petit Finlandais', pod: POD, conseils: rows[0].total });
  }

  if (req.method === 'GET' && path === '/categories') {
    return send(res, 200, CATEGORIES);
  }

  if (req.method === 'GET' && path === '/villes') {
    const { rows } = await pool.query('SELECT DISTINCT ville FROM conseils ORDER BY ville');
    return send(res, 200, rows.map((r) => r.ville));
  }

  if (path === '/conseils') {
    if (req.method === 'GET') {
      const where = [];
      const params = [];
      const categorie = url.searchParams.get('categorie');
      const ville = url.searchParams.get('ville');
      if (categorie) {
        params.push(categorie);
        where.push(`categorie = $${params.length}`);
      }
      if (ville) {
        params.push(ville);
        where.push(`LOWER(ville) = LOWER($${params.length})`);
      }
      const sql = `SELECT ${COLUMNS} FROM conseils
                   ${where.length ? 'WHERE ' + where.join(' AND ') : ''}
                   ORDER BY updated_at DESC, id DESC`;
      const { rows } = await pool.query(sql, params);
      return send(res, 200, rows);
    }
    if (req.method === 'POST') {
      const { value, errors } = validate(await readJson(req));
      if (errors) return send(res, 400, { error: 'Donnees invalides', details: errors });
      const { rows } = await pool.query(
        `INSERT INTO conseils (titre, categorie, ville, prix, contenu, auteur, latitude, longitude)
         VALUES ($1, $2, $3, $4, $5, $6, $7, $8) RETURNING ${COLUMNS}`,
        [value.titre, value.categorie, value.ville, value.prix, value.contenu, value.auteur,
          value.latitude, value.longitude],
      );
      return send(res, 201, rows[0]);
    }
  }

  if (id !== null) {
    if (req.method === 'GET') {
      const { rows } = await pool.query(`SELECT ${COLUMNS} FROM conseils WHERE id = $1`, [id]);
      return rows.length ? send(res, 200, rows[0]) : send(res, 404, { error: 'Conseil introuvable' });
    }
    if (req.method === 'PUT') {
      const { value, errors } = validate(await readJson(req));
      if (errors) return send(res, 400, { error: 'Donnees invalides', details: errors });
      const { rows } = await pool.query(
        `UPDATE conseils
         SET titre = $1, categorie = $2, ville = $3, prix = $4, contenu = $5, auteur = $6,
             latitude = $7, longitude = $8, updated_at = now()
         WHERE id = $9 RETURNING ${COLUMNS}`,
        [value.titre, value.categorie, value.ville, value.prix, value.contenu, value.auteur,
          value.latitude, value.longitude, id],
      );
      return rows.length ? send(res, 200, rows[0]) : send(res, 404, { error: 'Conseil introuvable' });
    }
    if (req.method === 'DELETE') {
      const { rowCount } = await pool.query('DELETE FROM conseils WHERE id = $1', [id]);
      return rowCount ? send(res, 204) : send(res, 404, { error: 'Conseil introuvable' });
    }
  }

  return send(res, 404, { error: 'Route inconnue' });
}

const server = http.createServer(async (req, res) => {
  try {
    await handle(req, res);
  } catch (err) {
    console.log(`Erreur ${req.method} ${req.url} : ${err.message}`);
    if (!res.headersSent) {
      send(res, err.status || 500, { error: err.status ? err.message : 'Erreur base de donnees' });
    }
  }
});

const PORT = process.env.PORT || 3000;
initDb().then(() => {
  server.listen(PORT, () => console.log(`Backend Le Petit Finlandais a l'ecoute sur le port ${PORT} (pod ${POD})`));
});
