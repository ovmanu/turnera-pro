import { inject, Injectable } from '@angular/core';
import { SUPABASE } from '../core/supabase';

export interface ServiceRow {
  id: number;
  name: string;
  duration_minutes: number;
  price: number;
  active: boolean;
}

export interface ServiceInput {
  name: string;
  duration_minutes: number;
  price: number;
}

export interface HoursRow {
  weekday: number;
  opens_at: string;
  closes_at: string;
}

export interface FutureAppointment {
  id: number;
  service_name: string;
  customer_name: string;
  starts_at: string;
  ends_at: string;
}

/** Why a settings write failed, from the database error. */
export type SettingsError = 'INVALID' | 'IN_USE' | 'UNKNOWN';

export class SettingsWriteError extends Error {
  constructor(readonly code: SettingsError) {
    super(code);
  }
}

function toWriteError(error: { code?: string; message?: string }): SettingsWriteError {
  // 23514 check violation, 23502 not null, 22P02 bad text; 23503 foreign key (appointments).
  if (error.code === '23503') return new SettingsWriteError('IN_USE');
  if (error.code === '23514' || error.code === '23502' || error.code === '22P02') {
    return new SettingsWriteError('INVALID');
  }
  return new SettingsWriteError('UNKNOWN');
}

/** Owner settings: services, weekly hours and slot step. Access is enforced by RLS. */
@Injectable({ providedIn: 'root' })
export class SettingsApi {
  private readonly supabase = inject(SUPABASE);

  async listServices(): Promise<ServiceRow[]> {
    const { data, error } = await this.supabase
      .from('services')
      .select('id, name, duration_minutes, price, active')
      .order('name')
      .order('id');
    if (error) throw new Error(error.message);
    return (data ?? []) as ServiceRow[];
  }

  async saveService(id: number | null, input: ServiceInput): Promise<void> {
    const { error } =
      id === null
        ? await this.supabase.from('services').insert(input)
        : await this.supabase.from('services').update(input).eq('id', id);
    if (error) throw toWriteError(error);
  }

  async setServiceActive(id: number, active: boolean): Promise<void> {
    const { error } = await this.supabase.from('services').update({ active }).eq('id', id);
    if (error) throw toWriteError(error);
  }

  /** Fails with IN_USE when appointments reference the service (the database restricts it). */
  async deleteService(id: number): Promise<void> {
    const { error } = await this.supabase.from('services').delete().eq('id', id);
    if (error) throw toWriteError(error);
  }

  async listHours(): Promise<HoursRow[]> {
    const { data, error } = await this.supabase
      .from('business_hours')
      .select('weekday, opens_at, closes_at')
      .order('weekday');
    if (error) throw new Error(error.message);
    return (data ?? []) as HoursRow[];
  }

  /** Replaces the weekly hours: rows for open days are upserted, other weekdays are removed. */
  async saveHours(open: HoursRow[]): Promise<void> {
    if (open.length > 0) {
      const { error } = await this.supabase
        .from('business_hours')
        .upsert(open, { onConflict: 'weekday' });
      if (error) throw toWriteError(error);
    }
    const keep = open.map((r) => r.weekday);
    const closed = [0, 1, 2, 3, 4, 5, 6].filter((d) => !keep.includes(d));
    if (closed.length > 0) {
      const { error } = await this.supabase.from('business_hours').delete().in('weekday', closed);
      if (error) throw toWriteError(error);
    }
  }

  async getSlotStep(): Promise<number> {
    const { data, error } = await this.supabase
      .from('settings')
      .select('slot_step_minutes')
      .single();
    if (error) throw new Error(error.message);
    return (data as { slot_step_minutes: number }).slot_step_minutes;
  }

  async setSlotStep(minutes: number): Promise<void> {
    const { error } = await this.supabase
      .from('settings')
      .update({ slot_step_minutes: minutes, updated_at: new Date().toISOString() })
      .eq('id', true);
    if (error) throw toWriteError(error);
  }

  /** Active appointments that have not started yet (to list the ones left outside new hours). */
  async listFutureActive(): Promise<FutureAppointment[]> {
    const { data, error } = await this.supabase
      .from('appointments')
      .select('id, service_name, customer_name, starts_at, ends_at')
      .eq('status', 'active')
      .gt('starts_at', new Date().toISOString())
      .order('starts_at');
    if (error) throw new Error(error.message);
    return (data ?? []) as FutureAppointment[];
  }
}
