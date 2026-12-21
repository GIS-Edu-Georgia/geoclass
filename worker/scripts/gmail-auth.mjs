// Gives the Worker permission to send letters from GIS GEORGIA's Gmail (src/mail.ts). Run once, from worker/:
//
//   npm run gmail:auth
//
// It asks for the OAuth client id and secret from Google Cloud (the secret shown as *), opens Google's sign-in, and
// puts GMAIL_CLIENT_ID, GMAIL_CLIENT_SECRET and GMAIL_REFRESH_TOKEN into the Worker's secrets with
// `wrangler secret put`. No value is printed or written to a file. Only the gmail.send scope is asked for: the
// Worker can send as the mailbox, never read it. Add --env staging (or any wrangler option) after `--` to pass it on.
import { spawn } from 'node:child_process';
import { createHash, randomBytes } from 'node:crypto';
import { createServer } from 'node:http';
import { stdin, stdout } from 'node:process';

const SCOPE = 'https://www.googleapis.com/auth/gmail.send';
const ACCOUNT = 'aigroegsig@gmail.com';
const wranglerArgs = process.argv.slice(2);

/**
 * Reads a line. The client id is shown as typed; the secret shows one * per character, so a second paste is seen.
 * A terminal's paste markers (ESC [200~ … ESC [201~) are left out.
 */
function ask(question, { hidden }) {
  return new Promise((resolve) => {
    stdout.write(question);
    let value = '';
    if (stdin.isTTY) stdin.setRawMode(true);
    stdin.resume();
    stdin.setEncoding('utf8');
    const onData = (chunk) => {
      for (const ch of chunk.replace(/\u001b\[20[01]~/g, '')) {
        if (ch === '\r' || ch === '\n') {
          if (stdin.isTTY) stdin.setRawMode(false);
          stdin.pause();
          stdin.off('data', onData);
          stdout.write('\n');
          resolve(value.trim());
          return;
        } else if (ch === '\u0003') {
          stdout.write('\n');
          process.exit(1);
        } else if (ch === '\u007f' || ch === '\b') {
          if (value) stdout.write('\b \b');
          value = value.slice(0, -1);
        } else if (ch >= ' ') {
          value += ch;
          stdout.write(hidden ? '*' : ch);
        }
      }
    };
    stdin.on('data', onData);
  });
}

const b64url = (buf) => buf.toString('base64').replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');

function putSecret(name, value) {
  return new Promise((resolve, reject) => {
    const p = spawn('npx', ['wrangler', 'secret', 'put', name, ...wranglerArgs], { stdio: ['pipe', 'inherit', 'inherit'] });
    p.stdin.end(value);
    p.on('close', (code) => (code === 0 ? resolve() : reject(new Error(`wrangler secret put ${name} failed (${code})`))));
  });
}

const clientId = await ask('OAuth client ID: ', { hidden: false });
if (!/^\d+-[a-z0-9]+\.apps\.googleusercontent\.com$/.test(clientId)) {
  console.error('ეს Client ID არ ჰგავს (…apps.googleusercontent.com, ერთხელ). თავიდან გაუშვი. / Not a client ID: run again.');
  process.exit(1);
}
const clientSecret = await ask('OAuth client secret (ჩანს * / shown as *): ', { hidden: true });
if (!/^GOCSPX-[A-Za-z0-9_-]{20,40}$/.test(clientSecret)) {
  console.error('ეს Client secret არ ჰგავს (GOCSPX-…, ერთხელ). თავიდან გაუშვი. / Not a client secret: run again.');
  process.exit(1);
}

const verifier = b64url(randomBytes(32));
const state = b64url(randomBytes(16));
let redirect = '';
const code = await new Promise((resolve, reject) => {
  const server = createServer((req, res) => {
    const url = new URL(req.url, 'http://127.0.0.1');
    if (url.pathname !== '/') return res.writeHead(404).end();
    const ok = url.searchParams.get('state') === state && url.searchParams.get('code');
    res.writeHead(200, { 'Content-Type': 'text/plain; charset=utf-8' });
    res.end(ok ? 'მზადაა. დახურე ეს ფანჯარა და დაბრუნდი ტერმინალში. / Done, go back to the terminal.' : 'Failed.');
    server.close();
    ok ? resolve(url.searchParams.get('code')) : reject(new Error(url.searchParams.get('error') ?? 'bad answer from Google'));
  });
  server.listen(0, '127.0.0.1', () => {
    redirect = `http://127.0.0.1:${server.address().port}`;
    const auth = new URL('https://accounts.google.com/o/oauth2/v2/auth');
    auth.search = new URLSearchParams({
      client_id: clientId,
      redirect_uri: redirect,
      response_type: 'code',
      scope: SCOPE,
      access_type: 'offline',
      prompt: 'consent',
      login_hint: ACCOUNT,
      state,
      code_challenge: b64url(createHash('sha256').update(verifier).digest()),
      code_challenge_method: 'S256',
    }).toString();
    console.log(`\nგახსენი ეს ბმული ბრაუზერში და შედი ${ACCOUNT}-ით / Open this link and sign in as ${ACCOUNT}:\n\n${auth}\n`);
  });
});

const res = await fetch('https://oauth2.googleapis.com/token', {
  method: 'POST',
  headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
  body: new URLSearchParams({
    client_id: clientId,
    client_secret: clientSecret,
    code,
    code_verifier: verifier,
    grant_type: 'authorization_code',
    redirect_uri: redirect,
  }),
});
const token = await res.json();
if (!res.ok || !token.refresh_token) throw new Error(`Google did not give a refresh token (${res.status} ${token.error ?? ''})`);
if (token.scope !== SCOPE) throw new Error('Google gave a different permission than gmail.send; nothing was saved.');

await putSecret('GMAIL_CLIENT_ID', clientId);
await putSecret('GMAIL_CLIENT_SECRET', clientSecret);
await putSecret('GMAIL_REFRESH_TOKEN', token.refresh_token);
console.log('\nმზადაა: სამივე საიდუმლო ჩაიწერა. / Done: the three secrets are saved.');
