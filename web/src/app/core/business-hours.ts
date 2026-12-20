import { inject, Injectable, signal } from '@angular/core';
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

/** Opening hours from the database, loaded once and shared by the header bar, landing and footer. */
@Injectable({ providedIn: 'root' })
export class BusinessHoursService {
  private readonly supabase = inject(SUPABASE);
  private started = false;

  readonly state = signal<LoadState>('loading');
  readonly lines = signal<string[]>([]);

  /** Starts the single request; later calls do nothing unless `retry` is true. */
  async load(retry = false): Promise<void> {
    if (this.started && !retry) return;
    this.started = true;
    this.state.set('loading');
    const { data, error } = await this.supabase.rpc('list_business_hours');
    if (error) {
      this.state.set('error');
      return;
    }
    this.lines.set(formatHoursLines((data ?? []) as HoursRow[]));
    this.state.set('ready');
  }
}
