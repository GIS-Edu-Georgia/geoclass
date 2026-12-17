import { DurableObject } from 'cloudflare:workers';
import { HttpError } from './validate';

/**
 * The map duel's link between the big screen and the teacher's phone (lib/duel/duel_link.dart). Each side leaves one
 * message, its latest, and waits for the other's. A room lives in memory only: nothing is written to storage, and it
 * is gone once nobody asks. After a restart the side that finds its message missing (`mine` false) sends it again.
 */
const SIDES = ['screen', 'phone'] as const;
type Side = (typeof SIDES)[number];
interface Message {
  rev: string;
  value: Record<string, unknown>;
}

const ROOM_RE = /^[A-Za-z0-9_-]{22}$/;
/** Shorter than the app's own time limit for a call (lib/api.dart). */
const WAIT_MS = 8000;
/** Between two waits a side is still there. */
const GONE_MS = 5000;
const MAX_MESSAGE_BYTES = 1024;

export class DuelRoom extends DurableObject<Env> {
  private messages: Partial<Record<Side, Message>> = {};
  private waiting: Record<Side, Set<() => void>> = { screen: new Set(), phone: new Set() };
  private seen: Record<Side, number> = { screen: 0, phone: 0 };

  async put(from: Side, value: Record<string, unknown>): Promise<void> {
    this.messages[from] = { rev: crypto.randomUUID(), value };
    this.seen[from] = Date.now();
    for (const wake of [...this.waiting[other(from)]]) wake();
  }

  /** The other side's message, at once if it isn't the one `last` names, else when it comes or after WAIT_MS. */
  async wait(side: Side, last: string | null, ms = WAIT_MS) {
    const from = other(side);
    if ((this.messages[from]?.rev ?? null) === last) {
      await new Promise<void>((resolve) => {
        const wake = () => {
          clearTimeout(timer);
          this.waiting[side].delete(wake);
          resolve();
        };
        const timer = setTimeout(wake, ms);
        this.waiting[side].add(wake);
      });
    }
    const now = Date.now();
    this.seen[side] = now;
    const message = this.messages[from];
    return {
      rev: message?.rev ?? null,
      value: message?.value ?? null,
      mine: this.messages[side] !== undefined,
      peer: this.waiting[from].size > 0 || now - this.seen[from] < GONE_MS,
    };
  }
}

const other = (side: Side): Side => (side === 'screen' ? 'phone' : 'screen');

/** `/api/duel/<room>/<side>`: POST leaves this side's message, GET waits for the other's. Teachers only. */
export async function duelRoute(
  env: Env,
  request: Request,
  url: URL,
  [, room, side]: string[],
  teacherId: string | null,
  json: (data: unknown) => Response,
  readBody: <T>(request: Request, maxBytes?: number) => Promise<T>,
): Promise<Response> {
  if (!ROOM_RE.test(room ?? '') || !SIDES.includes(side as Side)) throw new HttpError(404, 'not_found');
  // The teacher is part of the name, so a room is only reached with the key it was opened with.
  const stub = env.DUEL.get(env.DUEL.idFromName(`${teacherId ?? 'owner'}:${room}`));
  if (request.method === 'GET') return json(await stub.wait(side as Side, url.searchParams.get('seen')));
  if (request.method === 'POST') {
    const value = await readBody<Record<string, unknown> | null>(request, MAX_MESSAGE_BYTES);
    if (typeof value !== 'object' || value === null || Array.isArray(value)) throw new HttpError(400, 'bad_json');
    await stub.put(side as Side, value);
    return json({ ok: true });
  }
  throw new HttpError(404, 'not_found');
}
