import { outsideHours } from './outside-hours';
import { FutureAppointment, HoursRow } from './settings-api';

// 2030-01-07 is a Monday. 12:00Z = 09:00 in Buenos Aires.
const hours: HoursRow[] = [{ weekday: 1, opens_at: '09:00:00', closes_at: '12:00:00' }];

function appt(id: number, startsAt: string, endsAt: string): FutureAppointment {
  return { id, service_name: 'Corte', customer_name: 'Ana', starts_at: startsAt, ends_at: endsAt };
}

describe('outsideHours', () => {
  it('keeps inside appointments out of the list, including one ending exactly at closing', () => {
    const inside = appt(1, '2030-01-07T12:00:00Z', '2030-01-07T12:30:00Z');
    const atClosing = appt(2, '2030-01-07T14:30:00Z', '2030-01-07T15:00:00Z');
    expect(outsideHours([inside, atClosing], hours)).toEqual([]);
  });

  it('lists appointments on a closed weekday', () => {
    const tuesday = appt(1, '2030-01-08T12:00:00Z', '2030-01-08T12:30:00Z');
    expect(outsideHours([tuesday], hours)).toEqual([tuesday]);
  });

  it('lists appointments that start before opening or end after closing', () => {
    const early = appt(1, '2030-01-07T11:30:00Z', '2030-01-07T12:00:00Z');
    const late = appt(2, '2030-01-07T14:45:00Z', '2030-01-07T15:15:00Z');
    expect(outsideHours([early, late], hours)).toEqual([early, late]);
  });

  it('uses business time, not UTC, for the weekday', () => {
    // 02:00Z on Tuesday is Monday 23:00 in Buenos Aires: closed hours on Monday -> outside.
    const night = appt(1, '2030-01-08T02:00:00Z', '2030-01-08T02:30:00Z');
    expect(outsideHours([night], hours)).toEqual([night]);
  });
});
