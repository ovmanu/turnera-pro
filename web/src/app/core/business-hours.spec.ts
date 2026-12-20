import { TestBed } from '@angular/core/testing';
import { vi } from 'vitest';
import { BusinessHoursService, formatHoursLines, HoursRow } from './business-hours';
import { SUPABASE } from './supabase';

const row = (weekday: number, opens = '09:00:00', closes = '18:00:00'): HoursRow => ({
  weekday,
  opens_at: opens,
  closes_at: closes,
});

describe('formatHoursLines', () => {
  it('groups consecutive days with the same hours and lists closed days', () => {
    const rows = [1, 2, 3, 4, 5].map((d) => row(d));
    expect(formatHoursLines(rows)).toEqual([
      'Lunes a viernes · 09:00–18:00',
      'Sábados y domingos · cerrado',
    ]);
  });

  it('handles a single day, a pair and Sunday last', () => {
    const rows = [row(1), row(2), row(3, '10:00:00', '12:00:00'), row(6, '09:00:00', '14:00:00')];
    expect(formatHoursLines(rows)).toEqual([
      'Lunes y martes · 09:00–18:00',
      'Miércoles · 10:00–12:00',
      'Jueves y viernes · cerrado',
      'Sábados · 09:00–14:00',
      'Domingos · cerrado',
    ]);
  });

  it('says closed all week when there are no rows', () => {
    expect(formatHoursLines([])).toEqual(['Lunes a domingo · cerrado']);
  });
});

describe('BusinessHoursService', () => {
  function setup(result: { data: unknown; error: unknown }) {
    const rpc = vi.fn().mockResolvedValue(result);
    TestBed.configureTestingModule({ providers: [{ provide: SUPABASE, useValue: { rpc } }] });
    return { rpc, service: TestBed.inject(BusinessHoursService) };
  }

  it('loads once and exposes the lines', async () => {
    const { rpc, service } = setup({ data: [row(1)], error: null });
    await service.load();
    await service.load();
    expect(rpc).toHaveBeenCalledTimes(1);
    expect(rpc).toHaveBeenCalledWith('list_business_hours');
    expect(service.state()).toBe('ready');
    expect(service.lines()[0]).toBe('Lunes · 09:00–18:00');
  });

  it('reports an error and retries on demand', async () => {
    const { rpc, service } = setup({ data: null, error: { message: 'x' } });
    await service.load();
    expect(service.state()).toBe('error');
    rpc.mockResolvedValue({ data: [row(1)], error: null });
    await service.load(true);
    expect(service.state()).toBe('ready');
  });
});
