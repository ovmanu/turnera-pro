import { TestBed } from '@angular/core/testing';
import { vi } from 'vitest';
import { SUPABASE } from '../core/supabase';
import { SettingsApi, SettingsWriteError } from './settings-api';

describe('SettingsApi', () => {
  let api: SettingsApi;
  const calls: { op: string; args: unknown[] }[] = [];
  let result: { error: { code?: string; message?: string } | null; data?: unknown } = {
    error: null,
  };

  // A chainable, awaitable fake of the supabase query builder that records every call.
  function builder(): unknown {
    const proxy: unknown = new Proxy(() => undefined, {
      get(_t, prop: string) {
        if (prop === 'then') {
          return (resolve: (v: unknown) => void) => resolve(result);
        }
        return (...args: unknown[]) => {
          calls.push({ op: prop, args });
          return proxy;
        };
      },
    });
    return proxy;
  }

  beforeEach(() => {
    calls.length = 0;
    result = { error: null };
    TestBed.configureTestingModule({
      providers: [{ provide: SUPABASE, useValue: { from: vi.fn(() => builder()) } }],
    });
    api = TestBed.inject(SettingsApi);
  });

  it('maps database errors to stable write errors', async () => {
    result = { error: { code: '23503' } };
    await expect(api.deleteService(1)).rejects.toMatchObject({ code: 'IN_USE' });
    result = { error: { code: '23514' } };
    await expect(
      api.saveService(null, { name: '', duration_minutes: 1, price: 0 }),
    ).rejects.toMatchObject({
      code: 'INVALID',
    });
    result = { error: { code: 'XX000' } };
    const error = await api.setServiceActive(1, false).catch((e: unknown) => e);
    expect(error).toBeInstanceOf(SettingsWriteError);
    expect((error as SettingsWriteError).code).toBe('UNKNOWN');
  });

  it('inserts a new service and updates an existing one', async () => {
    await api.saveService(null, { name: 'A', duration_minutes: 30, price: 1 });
    expect(calls.map((c) => c.op)).toContain('insert');
    calls.length = 0;
    await api.saveService(7, { name: 'A', duration_minutes: 30, price: 1 });
    expect(calls.map((c) => c.op)).toEqual(expect.arrayContaining(['update', 'eq']));
    expect(calls.find((c) => c.op === 'eq')?.args).toEqual(['id', 7]);
  });

  it('upserts open days and deletes the closed ones', async () => {
    await api.saveHours([{ weekday: 1, opens_at: '09:00', closes_at: '18:00' }]);
    const upsert = calls.find((c) => c.op === 'upsert');
    expect(upsert?.args[1]).toEqual({ onConflict: 'weekday' });
    expect(calls.find((c) => c.op === 'in')?.args).toEqual(['weekday', [0, 2, 3, 4, 5, 6]]);
  });

  it('does not upsert nothing when every day is closed, and deletes all days', async () => {
    await api.saveHours([]);
    expect(calls.some((c) => c.op === 'upsert')).toBe(false);
    expect(calls.find((c) => c.op === 'in')?.args).toEqual(['weekday', [0, 1, 2, 3, 4, 5, 6]]);
  });

  it('updates the slot step on the single settings row', async () => {
    await api.setSlotStep(15);
    expect(calls.find((c) => c.op === 'update')?.args[0]).toMatchObject({ slot_step_minutes: 15 });
    expect(calls.find((c) => c.op === 'eq')?.args).toEqual(['id', true]);
  });
});
