import { inject, Injectable } from '@angular/core';
import { SUPABASE } from '../core/supabase';

export interface Service {
  id: number;
  name: string;
  duration_minutes: number;
  price: number;
}

export interface Confirmation {
  service_name: string;
  starts_at: string;
  ends_at: string;
}

/** Stable codes raised by the database functions; UNKNOWN covers anything else (network...). */
export type BookingErrorCode =
  'INVALID_INPUT' | 'INVALID_SERVICE' | 'PAST' | 'OUTSIDE_HOURS' | 'SLOT_TAKEN' | 'UNKNOWN';

const knownCodes: readonly BookingErrorCode[] = [
  'INVALID_INPUT',
  'INVALID_SERVICE',
  'PAST',
  'OUTSIDE_HOURS',
  'SLOT_TAKEN',
];

export class BookingError extends Error {
  constructor(readonly code: BookingErrorCode) {
    super(code);
  }
}

function toBookingError(error: { message?: string } | null): BookingError {
  const code = knownCodes.find((c) => c === error?.message) ?? 'UNKNOWN';
  return new BookingError(code);
}

/** Public booking API: thin wrapper over the RPC functions of B5 and B6. */
@Injectable({ providedIn: 'root' })
export class BookingApi {
  private readonly supabase = inject(SUPABASE);

  async listServices(): Promise<Service[]> {
    const { data, error } = await this.supabase.rpc('list_active_services');
    if (error) throw toBookingError(error);
    return (data ?? []) as Service[];
  }

  /** Free start times (ISO timestamps) for a service on a YYYY-MM-DD business date. */
  async getSlots(serviceId: number, date: string): Promise<string[]> {
    const { data, error } = await this.supabase.rpc('get_available_slots', {
      p_service_id: serviceId,
      p_date: date,
    });
    if (error) throw toBookingError(error);
    return ((data ?? []) as { starts_at: string }[]).map((row) => row.starts_at);
  }

  async book(
    serviceId: number,
    startsAt: string,
    customerName: string,
    customerPhone: string,
    customerEmail = '',
  ): Promise<Confirmation> {
    const { data, error } = await this.supabase.rpc('book_appointment', {
      p_service_id: serviceId,
      p_starts_at: startsAt,
      p_customer_name: customerName,
      p_customer_phone: customerPhone,
      p_customer_email: customerEmail.trim() || null,
    });
    if (error) throw toBookingError(error);
    const rows = (data ?? []) as Confirmation[];
    if (rows.length !== 1) throw new BookingError('UNKNOWN');
    return rows[0];
  }
}
