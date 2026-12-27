// Guests still in the menu, kept in a small JSON file so reminders survive a restart.
import { mkdirSync, readFileSync, renameSync, writeFileSync } from 'node:fs';
import { dirname } from 'node:path';
import type { MenuState } from './flow.ts';

/** Forget a guest after 24 h (WhatsApp's reply window; Chatwoot auto-resolves after 24 h too). */
const MAX_AGE_MS = 24 * 60 * 60 * 1000;
/** How long to remember the last time a chat was active, so a returning guest is spotted as a new session. */
const SEEN_MAX_AGE_MS = 60 * 24 * 60 * 60 * 1000;

interface Persisted {
  menu?: Record<string, MenuState>;
  /** conversation id → last-activity time (ms). */
  seen?: Record<string, number>;
}

export class StateStore {
  private readonly file: string | null;
  private readonly states = new Map<number, MenuState>();
  private readonly seen = new Map<number, number>();

  /** file = null keeps everything in memory (tests). */
  constructor(file: string | null) {
    this.file = file;
    if (!file) return;
    try {
      const data = JSON.parse(readFileSync(file, 'utf8')) as Persisted | Record<string, MenuState>;
      // New format is { menu, seen }; the old format was the states map on its own.
      const menu = ('menu' in data || 'seen' in data) ? ((data as Persisted).menu ?? {}) : (data as Record<string, MenuState>);
      const seen = ('menu' in data || 'seen' in data) ? ((data as Persisted).seen ?? {}) : {};
      for (const [id, state] of Object.entries(menu)) this.states.set(Number(id), state);
      for (const [id, at] of Object.entries(seen)) this.seen.set(Number(id), Number(at));
    } catch {
      // First start or unreadable file: start empty.
    }
  }

  get(id: number): MenuState | undefined {
    return this.states.get(id);
  }

  set(id: number, state: MenuState): void {
    this.states.set(id, state);
    this.save();
  }

  delete(id: number): void {
    if (this.states.delete(id)) this.save();
  }

  entries(): Array<[number, MenuState]> {
    return [...this.states.entries()];
  }

  /** Record that a chat was just active (a guest message), to measure the gap until the next one. */
  markSeen(id: number, now: number): void {
    this.seen.set(id, now);
    this.save();
  }

  lastSeen(id: number): number | undefined {
    return this.seen.get(id);
  }

  prune(now: number): void {
    let changed = false;
    for (const [id, state] of this.states) {
      if (now - state.lastListAt > MAX_AGE_MS) changed = this.states.delete(id) || changed;
    }
    for (const [id, at] of this.seen) {
      if (now - at > SEEN_MAX_AGE_MS) changed = this.seen.delete(id) || changed;
    }
    if (changed) this.save();
  }

  private save(): void {
    if (!this.file) return;
    mkdirSync(dirname(this.file), { recursive: true });
    const tmp = `${this.file}.tmp`;
    const data: Persisted = { menu: Object.fromEntries(this.states), seen: Object.fromEntries(this.seen) };
    writeFileSync(tmp, JSON.stringify(data));
    renameSync(tmp, this.file);
  }
}
