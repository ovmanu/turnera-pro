import { TestBed } from '@angular/core/testing';
import { vi } from 'vitest';
import { SUPABASE } from '../core/supabase';
import { AgendaApi, CancelError } from './agenda-api';

describe('AgendaApi', () => {
  const rpc = vi.fn();
  const query = {
    select: vi.fn(),
    gte: vi.fn(),
    lt: vi.fn(),
    order: vi.fn(),
  };
  let api: AgendaApi;

  beforeEach(() => {
    rpc.mockReset();
    for (const fn of [query.select, query.gte, query.lt]) fn.mockReset().mockReturnValue(query);
    query.order.mockReset().mockResolvedValue({ data: [{ id: 1 }], error: null });
    const from = vi.fn(() => query);
    TestBed.configureTestingModule({ providers: [{ provide: SUPABASE, useValue: { rpc, from } }] });
    api = TestBed.inject(AgendaApi);
  });

  it('reads one business day as a half-open range of instants', async () => {
    expect(await api.listDay('2030-01-07')).toEqual([{ id: 1 }]);
    expect(query.gte).toHaveBeenCalledWith('starts_at', '2030-01-07T03:00:00.000Z');
    expect(query.lt).toHaveBeenCalledWith('starts_at', '2030-01-08T03:00:00.000Z');
    expect(query.order).toHaveBeenCalledWith('starts_at');
  });

  it('throws when the read fails', async () => {
    query.order.mockResolvedValue({ data: null, error: { message: 'boom' } });
    await expect(api.listDay('2030-01-07')).rejects.toThrow('boom');
  });

  it('cancels through the RPC', async () => {
    rpc.mockResolvedValue({ error: null });
    await api.cancel(5);
    expect(rpc).toHaveBeenCalledWith('cancel_appointment', { p_id: 5 });
  });

  it('maps database error codes and anything else to UNKNOWN', async () => {
    rpc.mockResolvedValue({ error: { message: 'PAST' } });
    await expect(api.cancel(5)).rejects.toMatchObject({ code: 'PAST' });
    rpc.mockResolvedValue({ error: { message: 'weird' } });
    const error = await api.cancel(5).catch((e: unknown) => e);
    expect(error).toBeInstanceOf(CancelError);
    expect((error as CancelError).code).toBe('UNKNOWN');
  });
});
