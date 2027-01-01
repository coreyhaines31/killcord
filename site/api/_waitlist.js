// Shared by the Teams waitlist functions. Files starting with _ are not routes on Vercel.
// Postgres through node-postgres (the only dependency), email over PostShiba's HTTP inject.

const crypto = require('crypto');
const { Pool } = require('pg');

const INJECT_URL = 'https://inject.postshiba.com/api/inject/v1';
const FROM = 'corey@mail.killcord.app';

// Replies go to WAITLIST_REPLY_TO when it's a plain address, so the real inbox stays out of the public repo.
function replyTo() {
  const address = (process.env.WAITLIST_REPLY_TO || '').trim();
  return /^[^\s@<>,]+@[^\s@<>,]+\.[^\s@<>,]+$/.test(address) ? address : FROM;
}

function configured() {
  return Boolean(process.env.WAITLIST_DATABASE_URL && process.env.WAITLIST_HMAC_KEY);
}

// One small pool per function instance. Timeouts stay well inside the function's own limit so a slow
// database still gets the friendly error, and an idle connection dropped by the server must not crash it.
let pool;
function db() {
  if (!pool) {
    pool = new Pool({
      connectionString: process.env.WAITLIST_DATABASE_URL,
      max: 2,
      connectionTimeoutMillis: 4000,
      idleTimeoutMillis: 5000,
      query_timeout: 5000,
    });
    pool.on('error', () => {});
  }
  return pool;
}

// A connection can die while the instance is frozen between requests. Postgres's own errors carry a
// severity; anything else is the connection, so try once more on a fresh one.
async function sql(query, params = []) {
  try {
    return (await db().query(query, params)).rows;
  } catch (error) {
    if (error.severity) throw error;
    return (await db().query(query, params)).rows;
  }
}

function hmac(value) {
  return crypto.createHmac('sha256', process.env.WAITLIST_HMAC_KEY).update(value).digest('base64url');
}

function unsubscribeToken(id) {
  return `${id}.${hmac(`unsubscribe:${id}`)}`;
}

// Returns the signup id for a valid token, or null.
function readUnsubscribeToken(token) {
  if (typeof token !== 'string') return null;
  const [id, signature] = token.split('.');
  if (!/^[0-9a-f-]{36}$/.test(id || '') || !signature) return null;
  const expected = Buffer.from(hmac(`unsubscribe:${id}`));
  const given = Buffer.from(signature);
  return given.length === expected.length && crypto.timingSafeEqual(given, expected) ? id : null;
}

function siteUrl() {
  if (process.env.VERCEL_ENV === 'production') return 'https://killcord.app';
  return process.env.VERCEL_URL ? `https://${process.env.VERCEL_URL}` : 'http://localhost:4719';
}

function welcomeText(unsubscribeUrl) {
  return `You're on the list.

Kill Cord Teams gives your company one total for every API it pays for and keeps sending alerts while every Mac is asleep. Spend by person is coming soon. I'm opening it to a small group of companies first, starting with this list. If yours is one of the first 100, your first 3 months of Team are at the Solo price.

One question, so I build the right parts first:

Roughly what's your company's monthly API spend, and which providers?

Just reply to this email.

Corey Haines
Kill Cord

--
You're getting this because you joined the Kill Cord Teams waitlist at killcord.app/teams.
Unsubscribe: ${unsubscribeUrl}
`;
}

async function sendWelcome(email, id) {
  const auth = process.env.POSTSHIBA_INJECT_AUTH;
  if (!auth) throw new Error('POSTSHIBA_INJECT_AUTH is not set');
  const unsubscribeUrl = `${siteUrl()}/api/teams-waitlist-unsubscribe/?token=${unsubscribeToken(id)}`;
  const response = await fetch(INJECT_URL, {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      Authorization: `Basic ${Buffer.from(auth).toString('base64')}`,
    },
    body: JSON.stringify({
      envelope_sender: FROM,
      recipients: [{ email }],
      content: {
        text_body: welcomeText(unsubscribeUrl),
        headers: {
          From: `Corey Haines <${FROM}>`,
          To: email,
          'Reply-To': replyTo(),
          Subject: 'You’re on the Kill Cord Teams list',
          'List-Unsubscribe': `<${unsubscribeUrl}>`,
          'List-Unsubscribe-Post': 'List-Unsubscribe=One-Click',
          'X-Capsule-Unique-Args': JSON.stringify({ kind: 'teams-waitlist-welcome' }),
        },
      },
    }),
  });
  const result = await response.json().catch(() => ({}));
  if (!response.ok || result.success_count !== 1) {
    throw new Error(`PostShiba answered ${response.status}`);
  }
}

module.exports = { configured, sql, hmac, unsubscribeToken, readUnsubscribeToken, sendWelcome, welcomeText };
