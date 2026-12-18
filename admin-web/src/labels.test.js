import { afterEach, describe, expect, it, vi } from 'vitest';
import { RANGES, nepalTime, npr, rangeFor, weeklyTimes } from './labels.js';

afterEach(() => {
  vi.useRealTimers();
});

describe('npr', () => {
  it('groups rupees the South Asian way', () => {
    expect(npr(0)).toBe('Rs 0');
    expect(npr(1500)).toBe('Rs 1,500');
    expect(npr(100000)).toBe('Rs 1,00,000');
  });
});

describe('nepalTime', () => {
  it('shows Nepal time (UTC+5:45) whatever the browser time zone', () => {
    // 04:15 UTC is 10:00 in Kathmandu.
    expect(nepalTime('2026-12-19T04:15:00.000Z')).toBe('Sat 19 Dec, 10:00');
  });
});

describe('rangeFor', () => {
  // 2026-12-18 19:30 in Nepal (13:45 UTC), a Friday.
  const now = new Date('2026-12-18T13:45:00.000Z');

  it('starts each range at midnight Nepal time', () => {
    vi.useFakeTimers({ now });
    // Midnight on 18 Dec in Nepal is 17 Dec 18:15 UTC.
    expect(rangeFor('today')).toEqual({ from: '2026-12-17T18:15:00.000Z' });
    expect(rangeFor('7d')).toEqual({ from: '2026-12-11T18:15:00.000Z' });
    expect(rangeFor('30d')).toEqual({ from: '2026-11-18T18:15:00.000Z' });
    expect(rangeFor('month')).toEqual({ from: '2026-11-30T18:15:00.000Z' });
    expect(rangeFor('all')).toEqual({});
  });

  it('uses the Nepal date just after midnight there, while UTC is still the day before', () => {
    // 00:30 on 19 Dec in Nepal = 18:45 UTC on 18 Dec.
    vi.useFakeTimers({ now: new Date('2026-12-18T18:45:00.000Z') });
    expect(rangeFor('today')).toEqual({ from: '2026-12-18T18:15:00.000Z' });
  });

  it('has a label for every key it understands', () => {
    expect(RANGES.map(([key]) => key)).toEqual(['all', 'today', '7d', '30d', 'month']);
  });
});

describe('weeklyTimes', () => {
  it('lists weekly sessions with short day names', () => {
    expect(
      weeklyTimes([
        { weekday: 3, startTime: '17:30' },
        { weekday: 6, startTime: '10:00' },
      ]),
    ).toBe('Wed 17:30 · Sat 10:00');
  });
});
