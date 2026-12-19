import {
  addDays,
  businessDayRange,
  businessWeekdayAndMinutes,
  timeToMinutes,
  businessToday,
  formatBusinessDate,
  formatLongDate,
  formatPrice,
  formatTime,
} from './business-time';

describe('business-time', () => {
  it('uses the Buenos Aires date, not the UTC date', () => {
    // 02:00Z is still the previous evening in Buenos Aires (UTC-3).
    expect(businessToday(new Date('2030-01-08T02:00:00Z'))).toBe('2030-01-07');
    expect(businessToday(new Date('2030-01-08T03:00:00Z'))).toBe('2030-01-08');
  });

  it('adds days across month and year boundaries', () => {
    expect(addDays('2030-01-31', 1)).toBe('2030-02-01');
    expect(addDays('2030-12-25', 30)).toBe('2031-01-24');
    expect(addDays('2030-03-01', 0)).toBe('2030-03-01');
  });

  it('formats times in business time', () => {
    expect(formatTime('2030-01-07T12:00:00Z')).toBe('09:00');
    expect(formatTime('2030-01-08T02:30:00Z')).toBe('23:30');
  });

  it('formats dates in Spanish', () => {
    expect(formatLongDate('2030-01-07T12:00:00Z')).toBe('lunes, 7 de enero');
    expect(formatBusinessDate('2030-01-07')).toBe('lunes, 7 de enero');
  });

  it('formats prices in Argentine pesos', () => {
    expect(formatPrice(8000).replace(/\s/g, ' ')).toMatch(/^\$\s?8\.000,00$/);
  });
});

describe('businessDayRange', () => {
  it('returns the half-open range of a Buenos Aires day as UTC instants', () => {
    expect(businessDayRange('2030-01-07')).toEqual({
      start: '2030-01-07T03:00:00.000Z',
      end: '2030-01-08T03:00:00.000Z',
    });
    expect(businessDayRange('2030-12-31').end).toBe('2031-01-01T03:00:00.000Z');
  });
});

describe('weekday helpers', () => {
  it('gives weekday and minutes in business time', () => {
    expect(businessWeekdayAndMinutes('2030-01-07T12:00:00Z')).toEqual({
      weekday: 1,
      minutes: 540,
      date: '2030-01-07',
    });
    // 02:00Z is still the previous evening (Sunday 23:00) in Buenos Aires.
    expect(businessWeekdayAndMinutes('2030-01-07T02:00:00Z')).toEqual({
      weekday: 0,
      minutes: 1380,
      date: '2030-01-06',
    });
  });

  it('converts HH:MM and HH:MM:SS to minutes', () => {
    expect(timeToMinutes('09:30')).toBe(570);
    expect(timeToMinutes('18:00:00')).toBe(1080);
  });
});
