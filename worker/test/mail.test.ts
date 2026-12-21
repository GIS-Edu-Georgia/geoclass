import { describe, expect, it } from 'vitest';
import { extendMail, gmailSend, keyMail, mailAddress, mimeMessage, tbilisiDay } from '../src/mail';
import { HttpError } from '../src/validate';

const CONTACT_KA = 'დახმარება თუ დაგჭირდებათ, დამიკავშირდით: aigroegsig@gmail.com ან +995 579 32 06 18.';
const CONTACT_EN = 'If you need help, contact me at aigroegsig@gmail.com or +995 579 32 06 18.';

/** base64url back to text, as Gmail reads `raw`. */
function unraw(raw: string): string {
  const bin = atob(raw.replace(/-/g, '+').replace(/_/g, '/'));
  return new TextDecoder().decode(Uint8Array.from(bin, (c) => c.charCodeAt(0)));
}
function bodyOf(message: string): string {
  const b64 = message.split('\r\n\r\n')[1].replace(/\r\n/g, '');
  return new TextDecoder().decode(Uint8Array.from(atob(b64), (c) => c.charCodeAt(0)));
}

describe('mail texts', () => {
  // 2026-12-31 21:30 UTC is already 2027-01-01 in Tbilisi (UTC+4).
  const end = Date.UTC(2026, 11, 31, 21, 30) / 1000;

  it('dates are the day in Tbilisi', () => {
    expect(tbilisiDay(end)).toBe('2027-01-01');
  });

  it('a new key: the key, the site, the end date and where to ask for help, in both languages', () => {
    const m = keyMail('Nino', 'KEY-123', end, 'https://geoclass.qgis.ge');
    expect(m.subject).toBe('GeoClass: მასწავლებლის გასაღები / Teacher key');
    expect(m.text.match(/KEY-123/g)).toHaveLength(2);
    expect(m.text.match(/2027-01-01/g)).toHaveLength(2);
    expect(m.text).toContain('გამარჯობა, Nino!');
    expect(m.text).toContain('Hello, Nino!');
    expect(m.text).toContain('შედით https://geoclass.qgis.ge-ზე, ჩაწერეთ გასაღები და დააჭირეთ „შესვლას“.');
    expect(m.text).toContain(CONTACT_KA);
    expect(m.text).toContain(CONTACT_EN);
  });

  it('an extension: the new end date, no key', () => {
    const m = extendMail('Nino', end);
    expect(m.subject).toBe('GeoClass: გასაღების ვადა გაგრძელდა / Key extended');
    expect(m.text).toContain('თქვენი GeoClass მასწავლებლის გასაღების ვადა გაგრძელდა: ის ახლა მოქმედებს 2027-01-01-მდე.');
    expect(m.text).toContain('Your GeoClass teacher key has been extended: it now works until 2027-01-01.');
    expect(m.text).toContain(CONTACT_KA);
    expect(m.text).toContain(CONTACT_EN);
  });
});

describe('addresses', () => {
  it('takes one plain address', () => {
    expect(mailAddress('  nino@school.ge ')).toBe('nino@school.ge');
    expect(mailAddress('a.b-c+d@mail.example.com')).toBe('a.b-c+d@mail.example.com');
  });

  it('refuses anything else, above all a second line or a second address', () => {
    for (const bad of [
      undefined,
      42,
      '',
      'nino',
      'nino@',
      '@school.ge',
      'nino@school',
      'nino@school.ge\r\nBcc: x@y.ge',
      'nino@school.ge\nx',
      'nino@school.ge, x@y.ge',
      'Nino <nino@school.ge>',
      `${'a'.repeat(250)}@b.ge`,
    ]) {
      expect(() => mailAddress(bad), String(bad)).toThrow(HttpError);
    }
  });
});

describe('the message Gmail gets', () => {
  it('is UTF-8 with an encoded subject, from GIS GEORGIA', () => {
    const msg = unraw(mimeMessage('nino@school.ge', { subject: 'GeoClass: გასაღები', text: 'გამარჯობა!\nHello' }));
    const [head] = msg.split('\r\n\r\n');
    expect(head).toContain('From: GIS GEORGIA <aigroegsig@gmail.com>');
    expect(head).toContain('To: nino@school.ge');
    expect(head).toMatch(/^Subject: =\?UTF-8\?B\?[A-Za-z0-9+/=]+\?=$/m);
    expect(head).toContain('Content-Type: text/plain; charset=UTF-8');
    expect(head).toContain('Content-Transfer-Encoding: base64');
    expect(bodyOf(msg)).toBe('გამარჯობა!\r\nHello');
    const subject = head.match(/=\?UTF-8\?B\?(.+)\?=/)![1];
    expect(new TextDecoder().decode(Uint8Array.from(atob(subject), (c) => c.charCodeAt(0)))).toBe('GeoClass: გასაღები');
  });
});

describe('sending through Gmail', () => {
  const secrets = { GMAIL_CLIENT_ID: 'id', GMAIL_CLIENT_SECRET: 'secret', GMAIL_REFRESH_TOKEN: 'refresh' };
  type Call = { url: string; init: RequestInit };
  function fakeFetch(token: Response, send: Response) {
    const calls: Call[] = [];
    const f = (async (url: string, init: RequestInit) => {
      calls.push({ url, init });
      return url.includes('oauth2') ? token : send;
    }) as unknown as typeof fetch;
    return { f, calls };
  }
  const ok = () => new Response(JSON.stringify({ access_token: 'access' }), { status: 200 });

  it('swaps the refresh token for an access token, then sends the raw message', async () => {
    const { f, calls } = fakeFetch(ok(), new Response('{}', { status: 200 }));
    await gmailSend(secrets, 'RAW', f);
    expect(calls[0].url).toBe('https://oauth2.googleapis.com/token');
    const form = new URLSearchParams(String(calls[0].init.body));
    expect(Object.fromEntries(form)).toEqual({
      client_id: 'id',
      client_secret: 'secret',
      refresh_token: 'refresh',
      grant_type: 'refresh_token',
    });
    expect(calls[1].url).toBe('https://gmail.googleapis.com/gmail/v1/users/me/messages/send');
    expect(new Headers(calls[1].init.headers).get('Authorization')).toBe('Bearer access');
    expect(JSON.parse(String(calls[1].init.body))).toEqual({ raw: 'RAW' });
  });

  it('says so when it is not set up, when the permission is gone, or when Gmail fails', async () => {
    const status = async (p: Promise<unknown>) => p.then(() => null, (e: HttpError) => [e.status, e.message]);
    expect(await status(gmailSend({}, 'RAW', fakeFetch(ok(), ok()).f))).toEqual([503, 'mail_not_configured']);
    const gone = new Response('{"error":"invalid_grant"}', { status: 400 });
    expect(await status(gmailSend(secrets, 'RAW', fakeFetch(gone, ok()).f))).toEqual([502, 'mail_auth']);
    const down = new Response('nope', { status: 500 });
    expect(await status(gmailSend(secrets, 'RAW', fakeFetch(ok(), down).f))).toEqual([502, 'mail_failed']);
  });
});
