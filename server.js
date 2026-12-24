const express = require('express');
const mysql = require('mysql2/promise');
const { readFileSync } = require('node:fs');
const { join } = require('node:path');
const { setTimeout: delay } = require('node:timers/promises');

const delayText = readFileSync(join(__dirname, 'RESPONSE_DELAY'), 'utf8').trim();
const responseDelay = Number(delayText);
if (!/^\d+(\.\d+)?$/.test(delayText) || responseDelay > 5) {
  throw new Error('RESPONSE_DELAY must be a number between 0 and 5 seconds');
}

const app = express();
const pool = mysql.createPool({
  host: process.env.DB_HOST,
  user: process.env.DB_USER,
  password: process.env.DB_PASSWORD,
  database: process.env.DB_NAME,
  connectionLimit: 5
});
const priorities = ['Low', 'Medium', 'High'];

app.disable('x-powered-by');
app.set('view engine', 'ejs');
app.use(express.urlencoded({ extended: false, limit: '16kb' }));

function cleanText(value) {
  return typeof value === 'string' ? value.trim() : '';
}

app.get('/', async (req, res) => {
  if (responseDelay > 0) await delay(responseDelay * 1000);
  const q = cleanText(req.query.q).slice(0, 100);
  const [tasks] = await pool.execute(
    'SELECT * FROM tasks WHERE LOCATE(?, title) > 0 ORDER BY id DESC', [q]
  );
  res.render('index', {
    tasks, q, priorities,
    added: req.query.added === '1',
    error: { required: 'Title is required', length: 'Title must be at most 100 characters' }[
      cleanText(req.query.error)
    ]
  });
});

app.post('/add', async (req, res) => {
  const title = cleanText(req.body?.title);
  if (!title) return res.redirect(303, '/?error=required');
  if (title.length > 100) return res.redirect(303, '/?error=length');
  const description = cleanText(req.body.description).slice(0, 500);
  const priority = priorities.includes(req.body.priority) ? req.body.priority : 'Medium';
  await pool.execute(
    'INSERT INTO tasks (title, description, priority) VALUES (?, ?, ?)',
    [title, description, priority]
  );
  res.redirect(303, '/?added=1');
});

app.post('/complete/:id', async (req, res) => {
  await pool.execute('UPDATE tasks SET completed = TRUE WHERE id = ?', [req.params.id]);
  res.redirect(303, '/');
});

app.post('/delete/:id', async (req, res) => {
  await pool.execute('DELETE FROM tasks WHERE id = ?', [req.params.id]);
  res.redirect(303, '/');
});

app.get('/about', (req, res) => res.render('about'));
app.get('/health', async (req, res) => {
  await pool.query('SELECT 1');
  res.type('text').send('OK');
});

async function start() {
  await pool.query(`CREATE TABLE IF NOT EXISTS tasks (
    id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    title VARCHAR(100) NOT NULL,
    description VARCHAR(500) NOT NULL DEFAULT '',
    priority ENUM('Low', 'Medium', 'High') NOT NULL DEFAULT 'Medium',
    completed BOOLEAN NOT NULL DEFAULT FALSE
  )`);
  app.listen(3000, '0.0.0.0', () => console.log('TaskTracker listening on port 3000'));
}

start().catch(error => {
  console.error('TaskTracker startup failed:', error.message);
  process.exitCode = 1;
  void pool.end();
});
