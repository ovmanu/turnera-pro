import { inject, Injectable, signal } from '@angular/core';
import { businessToday } from './business-time';
import { SUPABASE } from './supabase';

export interface HoursRow {
  weekday: number; // 0 = Sunday ... 6 = Saturday
  opens_at: string; // HH:MM:SS
  closes_at: string;
}

type LoadState = 'loading' | 'ready' | 'error';

const days = ['domingo', 'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado'];
const plural = (d: string) => (d.endsWith('s') ? d : `${d}s`);
const cap = (s: string) => s.charAt(0).toUpperCase() + s.slice(1);

/**
 * Turns the rows of `list_business_hours` into display lines, grouping consecutive days (Monday
 * first) with the same hours, for example "Lunes a viernes · 09:00–18:00" and
 * "Sábados y domingos · cerrado". A day without a row is closed.
 */
export function formatHoursLines(rows: HoursRow[]): string[] {
  const order = [1, 2, 3, 4, 5, 6, 0];
  const byDay = new Map(
    rows.map((r) => [r.weekday, `${r.opens_at.slice(0, 5)}–${r.closes_at.slice(0, 5)}`]),
  );
  const runs: { from: number; to: number; text: string }[] = [];
  order.forEach((d, i) => {
    const text = byDay.get(d) ?? 'cerrado';
    const last = runs[runs.length - 1];
    if (last && last.text === text) last.to = i;
    else runs.push({ from: i, to: i, text });
  });
  return runs.map(({ from, to, text }) => {
    const a = days[order[from]];
    const b = days[order[to]];
    const label =
      from === to ? plural(a) : to === from + 1 ? `${plural(a)} y ${plural(b)}` : `${a} a ${b}`;
    return `${cap(label)} · ${text}`;
  });
}

/** Hours of one weekday for the bar: "09:00–18:00" or "cerrado" (a day without a row is closed). */
export function hoursForWeekday(rows: HoursRow[], weekday: number): string {
  const r = rows.find((x) => x.weekday === weekday);
  return r ? `${r.opens_at.slice(0, 5)}–${r.closes_at.slice(0, 5)}` : 'cerrado';
}

/** Weekday (0 = Sunday) of a YYYY-MM-DD business date. */
function weekdayOf(date: string): number {
  const [y, m, d] = date.split('-').map(Number);
  return new Date(Date.UTC(y, m - 1, d)).getUTCDay();
}

/**
 * Opening hours from the database, loaded once and shared by the header bar, landing and footer.
 * One request at a time: concurrent callers get the same promise, a forced reload supersedes an
 * older answer, and a rejected call ends in the error state (never stuck on loading).
 */
@Injectable({ providedIn: 'root' })
export class BusinessHoursService {
  private readonly supabase = inject(SUPABASE);
  private started = false;
  private pending: Promise<void> | null = null;
  private requests = 0;

  readonly state = signal<LoadState>('loading');
  readonly lines = signal<string[]>([]);
  /** Hours of today in Buenos Aires, for the top bar ("09:00–18:00" or "cerrado"); null until loaded. */
  readonly today = signal<string | null>(null);

  /** Starts the request; later calls share it unless `retry` forces a new one. */
  load(retry = false): Promise<void> {
    if (this.started && !retry) return this.pending ?? Promise.resolve();
    this.started = true;
    const request = ++this.requests;
    this.state.set('loading');
    const run = this.fetch(request);
    this.pending = run;
    return run;
  }

  private async fetch(request: number): Promise<void> {
    try {
      const { data, error } = await this.supabase.rpc('list_business_hours');
      if (request !== this.requests) return;
      if (error) throw error;
      const rows = (data ?? []) as HoursRow[];
      this.lines.set(formatHoursLines(rows));
      this.today.set(hoursForWeekday(rows, weekdayOf(businessToday())));
      this.state.set('ready');
    } catch {
      if (request !== this.requests) return;
      this.state.set('error');
    }
  }
}
