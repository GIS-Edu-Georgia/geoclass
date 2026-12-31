import { describe, expect, it } from 'vitest';
import { bandOf, lineShare, metresToLines, type Line } from '../src/games/range_shape';

// About 40.5 km from west to east at 42.5° north, and a second part after a gap.
const ridge: Line[] = [[[43, 42.5], [43.25, 42.5], [43.493, 42.5]]];
const north = (km: number) => 42.5 + km / 111.2;
const drawn = (west: number, east: number, km = 0): Line => [[west, north(km)], [east, north(km)]];

describe('a range as a line', () => {
  it('metres to the nearest point of the line, not only to its corners', () => {
    expect(metresToLines(ridge, 42.5, 43.1)).toBeCloseTo(0, 3);
    expect(metresToLines(ridge, north(3), 43.1)).toBeCloseTo(3000, -1);
    // Beyond its end the line does not go on.
    expect(metresToLines(ridge, 42.5, 43.493 + 10 / 82)).toBeGreaterThan(9800);
    // In a gap between two parts there is no line.
    const two: Line[] = [[[43, 42.5], [43.1, 42.5]], [[43.3, 42.5], [43.4, 42.5]]];
    expect(metresToLines(two, 42.5, 43.2)).toBeGreaterThan(8000);
  });
  it('the whole line drawn, in either direction and roughly, earns everything', () => {
    expect(lineShare(ridge, drawn(43, 43.493))).toBeCloseTo(1, 2);
    expect(lineShare(ridge, drawn(43.493, 43))).toBeCloseTo(1, 2);
    expect(lineShare(ridge, drawn(43, 43.493, 4))).toBeGreaterThan(0.95);
  });
  it('neither a short piece nor a line over the whole map earns it all', () => {
    const half = lineShare(ridge, drawn(43, 43.18)), far = lineShare(ridge, drawn(41, 46));
    expect(half).toBeGreaterThan(0.5);
    expect(half).toBeLessThan(0.8);
    expect(far).toBeLessThan(0.35);
    expect(lineShare(ridge, drawn(43, 43.493, 12))).toBe(0);
    // A scribble that crosses the range stays mostly beside it.
    expect(lineShare(ridge, [[43.2, north(-40)], [43.25, north(40)], [43.3, north(-40)]])).toBeLessThan(0.4);
  });
  it('the same place tapped many times is not a line', () => {
    expect(lineShare(ridge, [[43.2, 42.5], [43.2, 42.5]])).toBe(0);
  });
  it('the band is 5 km, and narrower for a short range', () => {
    expect(bandOf(700_000)).toBe(5000);
    expect(bandOf(24_000)).toBe(4000);
  });
});
