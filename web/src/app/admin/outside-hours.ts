import { businessWeekdayAndMinutes, timeToMinutes } from '../core/business-time';
import { FutureAppointment, HoursRow } from './settings-api';

/**
 * Appointments that do not fit the weekly hours (informational: they are kept as they are).
 * Closed weekday, starts before opening, or ends after closing (or on another day).
 */
export function outsideHours(
  appointments: FutureAppointment[],
  hours: HoursRow[],
): FutureAppointment[] {
  return appointments.filter((a) => {
    const start = businessWeekdayAndMinutes(a.starts_at);
    const end = businessWeekdayAndMinutes(a.ends_at);
    const day = hours.find((h) => h.weekday === start.weekday);
    if (!day) return true;
    if (end.date !== start.date) return true;
    return (
      start.minutes < timeToMinutes(day.opens_at) || end.minutes > timeToMinutes(day.closes_at)
    );
  });
}
