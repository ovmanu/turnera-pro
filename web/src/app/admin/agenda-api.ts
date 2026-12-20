import { inject, Injectable } from '@angular/core';
import { businessDayRange } from '../core/business-time';
import { SUPABASE } from '../core/supabase';

export interface AgendaItem {
  id: number;
  service_name: string;
  customer_name: string;
  customer_phone: string;
  customer_email: string | null;
  starts_at: string;
  ends_at: string;
  status: 'active' | 'cancelled';
}

/** Stable codes raised by cancel_appointment; UNKNOWN covers anything else (network...). */
export type CancelErrorCode =
  'FORBIDDEN' | 'INVALID_INPUT' | 'NOT_FOUND' | 'ALREADY_CANCELLED' | 'PAST' | 'UNKNOWN';

const knownCodes: readonly CancelErrorCode[] = [
  'FORBIDDEN',
  'INVALID_INPUT',
  'NOT_FOUND',
  'ALREADY_CANCELLED',
  'PAST',
];

export class CancelError extends Error {
  constructor(readonly code: CancelErrorCode) {
    super(code);
  }
}

/** Owner agenda: reads appointments (RLS: owner only) and cancels through the RPC. */
@Injectable({ providedIn: 'root' })
export class AgendaApi {
  private readonly supabase = inject(SUPABASE);

  async listDay(date: string): Promise<AgendaItem[]> {
    const { start, end } = businessDayRange(date);
    const { data, error } = await this.supabase
      .from('appointments')
      .select(
        'id, service_name, customer_name, customer_phone, customer_email, starts_at, ends_at, status',
      )
      .gte('starts_at', start)
      .lt('starts_at', end)
      .order('starts_at');
    if (error) throw new Error(error.message);
    return (data ?? []) as AgendaItem[];
  }

  async cancel(id: number): Promise<void> {
    const { error } = await this.supabase.rpc('cancel_appointment', { p_id: id });
    if (error) {
      throw new CancelError(knownCodes.find((c) => c === error.message) ?? 'UNKNOWN');
    }
  }
}
