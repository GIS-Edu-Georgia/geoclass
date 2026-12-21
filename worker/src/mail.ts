import { HttpError } from './validate';

/**
 * Letters to teachers, sent from GIS GEORGIA's Gmail through the Gmail API. The Worker holds a refresh token that
 * Google gave for the gmail.send scope only: it can send as that mailbox, never read or delete its mail. The owner
 * can take it back at https://myaccount.google.com/permissions. Nothing about a letter is stored here; Gmail keeps
 * the sent copy.
 */

export const SENDER = 'aigroegsig@gmail.com';
const SUPPORT_PHONE = '+995 579 32 06 18';
const SITE = 'https://geoclass.qgis.ge';

export type MailSecrets = { GMAIL_CLIENT_ID?: string; GMAIL_CLIENT_SECRET?: string; GMAIL_REFRESH_TOKEN?: string };
export type Mail = { subject: string; text: string };

/** The day as teachers in Georgia read it, e.g. 2027-01-01. */
export function tbilisiDay(seconds: number): string {
  return new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Tbilisi', year: 'numeric', month: '2-digit', day: '2-digit' }).format(
    new Date(seconds * 1000),
  );
}

const helpKa = `დახმარება თუ დაგჭირდებათ, დამიკავშირდით: ${SENDER} ან ${SUPPORT_PHONE}.`;
const helpEn = `If you need help, contact me at ${SENDER} or ${SUPPORT_PHONE}.`;

/** A new teacher's key. The same words as the message the app shows the owner (keyMessage in lib/teachers_page.dart). */
export function keyMail(name: string, key: string, expiresAt: number, url = SITE): Mail {
  const day = tbilisiDay(expiresAt);
  return {
    subject: 'GeoClass: მასწავლებლის გასაღები / Teacher key',
    text: [
      `გამარჯობა, ${name}!`,
      `თქვენი GeoClass მასწავლებლის გასაღები: ${key}`,
      `შედით ${url}-ზე, ჩაწერეთ გასაღები და დააჭირეთ „შესვლას“. გასაღები მოქმედებს ${day}-მდე. ` +
        'ნუ გაუზიარებთ სხვას: ვისაც ის აქვს, თქვენს სესიებს ხედავს.',
      helpKa,
      '',
      `Hello, ${name}!`,
      `Your GeoClass teacher key: ${key}`,
      `Open ${url}, enter the key and press "Sign in". The key works until ${day}. ` +
        'Do not share it: whoever has it sees your sessions.',
      helpEn,
    ].join('\n'),
  };
}

/** A teacher's key works longer now. The key itself is not in it: the server doesn't have it. */
export function extendMail(name: string, expiresAt: number): Mail {
  const day = tbilisiDay(expiresAt);
  return {
    subject: 'GeoClass: გასაღების ვადა გაგრძელდა / Key extended',
    text: [
      `გამარჯობა, ${name}!`,
      `თქვენი GeoClass მასწავლებლის გასაღების ვადა გაგრძელდა: ის ახლა მოქმედებს ${day}-მდე. გასაღები იგივე რჩება.`,
      helpKa,
      '',
      `Hello, ${name}!`,
      `Your GeoClass teacher key has been extended: it now works until ${day}. The key stays the same.`,
      helpEn,
    ].join('\n'),
  };
}

/** To GIS GEORGIA: a teacher asked for a key in the app. The owner approves or refuses it under Settings > Teachers. */
export function requestMail(name: string, email: string, phone: string | null): Mail {
  // The name is the asker's own text: no line breaks or control characters in the subject.
  const oneLine = name.replace(/[\u0000-\u001f\u007f]+/g, ' ').trim();
  return {
    subject: `GeoClass: გასაღების მოთხოვნა / Key request — ${oneLine}`,
    text: [
      'მასწავლებელი გასაღებს ითხოვს. / A teacher asks for a key.',
      '',
      `სახელი / Name: ${oneLine}`,
      `ელფოსტა / Email: ${email}`,
      `ტელეფონი / Phone: ${phone ?? '—'}`,
      '',
      `დაადასტურე ან უარყავი: პარამეტრები → მასწავლებლები / Approve or refuse in Settings → Teachers: ${SITE}`,
    ].join('\n'),
  };
}

const ADDRESS_RE = /^[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(\.[A-Za-z0-9-]+)+$/;

/** One plain address, or 400. No spaces, commas or line breaks, so nothing can be added to the letter's head. */
export function mailAddress(value: unknown): string {
  const to = typeof value === 'string' ? value.trim() : '';
  if (to.length > 254 || !ADDRESS_RE.test(to)) throw new HttpError(400, 'bad_email');
  return to;
}

function base64(bytes: Uint8Array): string {
  let bin = '';
  for (const b of bytes) bin += String.fromCharCode(b);
  return btoa(bin);
}
const utf8 = (text: string) => new TextEncoder().encode(text);

/** The whole letter as Gmail's `raw`: base64url of a plain-text UTF-8 message. */
export function mimeMessage(to: string, mail: Mail): string {
  const body = base64(utf8(mail.text.replace(/\r?\n/g, '\r\n'))).replace(/.{1,76}/g, '$&\r\n');
  const message = [
    `From: GIS GEORGIA <${SENDER}>`,
    `To: ${to}`,
    `Subject: =?UTF-8?B?${base64(utf8(mail.subject))}?=`,
    'MIME-Version: 1.0',
    'Content-Type: text/plain; charset=UTF-8',
    'Content-Transfer-Encoding: base64',
    '',
    body,
  ].join('\r\n');
  return base64(utf8(message)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
}

/** Sends a letter made by mimeMessage. Google's own replies are not passed on: they could carry details of the account. */
export async function gmailSend(secrets: MailSecrets, raw: string, f: typeof fetch = fetch): Promise<void> {
  const { GMAIL_CLIENT_ID: id, GMAIL_CLIENT_SECRET: secret, GMAIL_REFRESH_TOKEN: refresh } = secrets;
  if (!id || !secret || !refresh) throw new HttpError(503, 'mail_not_configured');
  const tokenRes = await f('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body: new URLSearchParams({ client_id: id, client_secret: secret, refresh_token: refresh, grant_type: 'refresh_token' }).toString(),
  });
  // 400/401 here: the permission was taken back or has run out, and the owner has to give it again.
  if (tokenRes.status === 400 || tokenRes.status === 401) throw new HttpError(502, 'mail_auth');
  const access = tokenRes.ok ? ((await tokenRes.json()) as { access_token?: string }).access_token : undefined;
  if (!access) throw new HttpError(502, 'mail_failed');
  const sent = await f('https://gmail.googleapis.com/gmail/v1/users/me/messages/send', {
    method: 'POST',
    headers: { Authorization: `Bearer ${access}`, 'Content-Type': 'application/json' },
    body: JSON.stringify({ raw }),
  });
  if (!sent.ok) throw new HttpError(502, 'mail_failed');
}
