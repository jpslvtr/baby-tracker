import { expect, test } from 'vitest';
import { parseConfig } from './config-schema';
import { detectBrand } from './formula';
import { getSleepDayBounds, parseTZDateTime, sleepBetween } from './time';
import example from '../tools/example.config.json';

const HOUR = 60 * 60 * 1000;
const at = parseTZDateTime;
const sleep = (start: string, end: string) => ({ startTime: at(start), endTime: at(end) });
const sleepOn = (sleeps: ReturnType<typeof sleep>[], year: number, month: number, day: number) => {
    const { start, end } = getSleepDayBounds(new Date(year, month - 1, day));
    return sleepBetween(sleeps, start, end);
};

test('a night counts once, toward the day it ends on', () => {
    const night = [sleep('2026-06-01T20:00', '2026-06-02T06:00')];
    expect(sleepOn(night, 2026, 6, 1).ms).toBe(0);
    expect(sleepOn(night, 2026, 6, 2)).toEqual({ ms: 10 * HOUR, count: 1 });
    expect(sleepOn(night, 2026, 6, 3).ms).toBe(0);
});

test('a sleep both parents logged counts once', () => {
    const naps = [
        sleep('2026-06-01T13:10', '2026-06-01T14:00'),
        sleep('2026-06-01T13:00', '2026-06-01T14:30')
    ];
    expect(sleepOn(naps, 2026, 6, 1)).toEqual({ ms: 1.5 * HOUR, count: 1 });
});

test('sleep is measured in real hours when the clocks change', () => {
    expect(sleepOn([sleep('2026-03-07T22:00', '2026-03-08T06:00')], 2026, 3, 8).ms).toBe(7 * HOUR);
});

test('a sleep in progress counts up to now, unless it was forgotten', () => {
    const now = Date.now();
    const open = (hoursAgo: number) => [{ startTime: new Date(now - hoursAgo * HOUR), endTime: null }];
    const total = (hoursAgo: number) => sleepBetween(open(hoursAgo), new Date(now - 90 * HOUR), new Date(now + HOUR));
    expect(total(2).ms / HOUR).toBeCloseTo(2, 2);
    expect(total(30)).toEqual({ ms: 0, count: 0 });
});

test('the brand of a bottle comes from its field, or the first note line of older ones', () => {
    expect(detectBrand({ formulaType: 'Kendamil', notes: 'Bobbie\n' })).toBe('Kendamil');
    expect(detectBrand({ notes: 'Enfamil\nhalf' })).toBe('Enfamil');
    expect(detectBrand({ notes: 'half' })).toBe('');
});

test('broken settings are refused', () => {
    expect(() => parseConfig(example)).not.toThrow();
    expect(() => parseConfig({ ...example, birthDate: '2026-02-30' })).toThrow('birthDate');
});
