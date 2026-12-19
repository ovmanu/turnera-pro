/** Business time zone: every date and time shown or chosen is in this zone. */
export const BUSINESS_TIME_ZONE = 'America/Argentina/Buenos_Aires';

/** Days ahead that can be booked (same rule as the database). */
export const BOOKING_HORIZON_DAYS = 30;

const isoDate = new Intl.DateTimeFormat('en-CA', {
  timeZone: BUSINESS_TIME_ZONE,
  year: 'numeric',
  month: '2-digit',
  day: '2-digit',
});

/** Today's date in the business time zone, as YYYY-MM-DD. */
export function businessToday(now: Date = new Date()): string {
  return isoDate.format(now);
}

/** Adds days to a YYYY-MM-DD date (calendar arithmetic, no time zone involved). */
export function addDays(date: string, days: number): string {
  const [y, m, d] = date.split('-').map(Number);
  return new Date(Date.UTC(y, m - 1, d + days)).toISOString().slice(0, 10);
}

const timeFormat = new Intl.DateTimeFormat('es-AR', {
  timeZone: BUSINESS_TIME_ZONE,
  hour: '2-digit',
  minute: '2-digit',
  hour12: false,
});

const longDateFormat = new Intl.DateTimeFormat('es-AR', {
  timeZone: BUSINESS_TIME_ZONE,
  weekday: 'long',
  day: 'numeric',
  month: 'long',
});

/** "09:30" in business time for an ISO timestamp. */
export function formatTime(iso: string): string {
  return timeFormat.format(new Date(iso));
}

/** "lunes, 28 de diciembre" in business time for an ISO timestamp. */
export function formatLongDate(iso: string): string {
  return longDateFormat.format(new Date(iso));
}

/** "lunes, 28 de diciembre" for a YYYY-MM-DD business date. */
export function formatBusinessDate(date: string): string {
  // Noon UTC is the same calendar day in Buenos Aires (UTC-3).
  return longDateFormat.format(new Date(`${date}T12:00:00Z`));
}

const priceFormat = new Intl.NumberFormat('es-AR', { style: 'currency', currency: 'ARS' });

export function formatPrice(price: number): string {
  return priceFormat.format(price);
}

/**
 * [start, end) of a YYYY-MM-DD business day as ISO instants. Buenos Aires has no daylight
 * saving time (fixed UTC-3), so a constant offset is exact.
 */
export function businessDayRange(date: string): { start: string; end: string } {
  const next = addDays(date, 1);
  return {
    start: new Date(`${date}T00:00:00-03:00`).toISOString(),
    end: new Date(`${next}T00:00:00-03:00`).toISOString(),
  };
}

/** Weekday (0 = Sunday) and minutes since midnight of an instant, in business time (fixed UTC-3). */
export function businessWeekdayAndMinutes(iso: string): {
  weekday: number;
  minutes: number;
  date: string;
} {
  const local = new Date(new Date(iso).getTime() - 3 * 3600 * 1000);
  return {
    weekday: local.getUTCDay(),
    minutes: local.getUTCHours() * 60 + local.getUTCMinutes(),
    date: local.toISOString().slice(0, 10),
  };
}

/** "HH:MM[:SS]" to minutes since midnight. */
export function timeToMinutes(time: string): number {
  const [h, m] = time.split(':').map(Number);
  return h * 60 + m;
}
