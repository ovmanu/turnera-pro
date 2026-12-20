import { TestBed } from '@angular/core/testing';
import { vi } from 'vitest';
import { SUPABASE } from '../core/supabase';
import { BookingApi, BookingError } from './booking-api';

describe('BookingApi', () => {
  const rpc = vi.fn();
  let api: BookingApi;

  beforeEach(() => {
    rpc.mockReset();
    TestBed.configureTestingModule({ providers: [{ provide: SUPABASE, useValue: { rpc } }] });
    api = TestBed.inject(BookingApi);
  });

  it('lists services', async () => {
    rpc.mockResolvedValue({ data: [{ id: 1 }], error: null });
    expect(await api.listServices()).toEqual([{ id: 1 }]);
    expect(rpc).toHaveBeenCalledWith('list_active_services');
  });

  it('maps slot rows to timestamps and sends the RPC parameters', async () => {
    rpc.mockResolvedValue({ data: [{ starts_at: 'a' }, { starts_at: 'b' }], error: null });
    expect(await api.getSlots(3, '2030-01-07')).toEqual(['a', 'b']);
    expect(rpc).toHaveBeenCalledWith('get_available_slots', {
      p_service_id: 3,
      p_date: '2030-01-07',
    });
  });

  it('returns an empty list when there is no data', async () => {
    rpc.mockResolvedValue({ data: null, error: null });
    expect(await api.getSlots(3, '2030-01-07')).toEqual([]);
  });

  it('books and returns the single confirmation row', async () => {
    const row = { service_name: 'Corte', starts_at: 's', ends_at: 'e' };
    rpc.mockResolvedValue({ data: [row], error: null });
    expect(await api.book(1, 's', 'Ana', '1155551234')).toEqual(row);
    await api.book(1, 's', 'Ana', '1155551234', ' ana@example.com ');
    expect(rpc).toHaveBeenLastCalledWith(
      'book_appointment',
      expect.objectContaining({ p_customer_email: 'ana@example.com' }),
    );
    expect(rpc).toHaveBeenCalledWith('book_appointment', {
      p_service_id: 1,
      p_starts_at: 's',
      p_customer_name: 'Ana',
      p_customer_phone: '1155551234',
      p_customer_email: null,
    });
  });

  it('maps known database error codes', async () => {
    rpc.mockResolvedValue({ data: null, error: { message: 'SLOT_TAKEN' } });
    await expect(api.book(1, 's', 'Ana', '1155551234')).rejects.toMatchObject({
      code: 'SLOT_TAKEN',
    });
  });

  it('maps unknown errors to UNKNOWN', async () => {
    rpc.mockResolvedValue({ data: null, error: { message: 'boom' } });
    const error = await api.listServices().catch((e: unknown) => e);
    expect(error).toBeInstanceOf(BookingError);
    expect((error as BookingError).code).toBe('UNKNOWN');
  });

  it('treats an unexpected booking result as UNKNOWN', async () => {
    rpc.mockResolvedValue({ data: [], error: null });
    await expect(api.book(1, 's', 'Ana', '1155551234')).rejects.toMatchObject({
      code: 'UNKNOWN',
    });
  });
});
