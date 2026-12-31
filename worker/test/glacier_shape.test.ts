import { describe, expect, it } from 'vitest';
import { drawnShare, metresFrom, type Ring } from '../src/games/glacier_shape';
import { nameKey, romanised } from '../src/games/feature_names';

// A square of about 5.5 by 5.6 km at 43° north; [lon, lat] as in the data.
const square: Ring[] = [[[43, 43], [43.0685, 43], [43.0685, 43.05], [43, 43.05]]];

describe('how far a touch is from an outline', () => {
  it('nothing inside, and the nearest edge from outside', () => {
    expect(metresFrom(square, 43.02, 43.03)).toBe(0);
    expect(metresFrom(square, 43.06, 43.03)).toBeCloseTo(1112, -1);
    // From a corner: neither edge's line, but the corner itself.
    expect(metresFrom(square, 42.99, 42.99)).toBeCloseTo(Math.hypot(1112, 813), -1.5);
  });
  it('a glacier in two parts: the nearer part', () => {
    const two = [...square, [[43.2, 43], [43.25, 43], [43.25, 43.05]] as Ring];
    expect(metresFrom(two, 43.02, 43.24)).toBe(0);
    expect(metresFrom(two, 43.02, 43.1)).toBeLessThan(2700);
  });
});

describe('how well an outline is drawn', () => {
  const drawn = (w: number): Ring => [[43, 43], [43 + 0.0685 * w, 43], [43 + 0.0685 * w, 43.05], [43, 43.05]];
  it('all the points from half overlap, none up to a tenth, evenly between', () => {
    expect(drawnShare(square, drawn(1))).toBe(1);
    expect(drawnShare(square, drawn(0.5))).toBeCloseTo(1, 2);
    expect(drawnShare(square, drawn(0.3))).toBeCloseTo(0.5, 2);
    expect(drawnShare(square, drawn(0.1))).toBeCloseTo(0, 2);
  });
  it('a huge outline around everything earns nothing', () => {
    expect(drawnShare(square, [[41, 41], [46, 41], [46, 44], [41, 44]])).toBe(0);
  });
  it('a line without an area earns nothing', () => {
    expect(drawnShare(square, [[43, 43.02], [43.03, 43.02], [43.06, 43.02]])).toBe(0);
  });
});

describe('names of glaciers', () => {
  it('the word "glacier" may be left out, in both languages', () => {
    for (const n of ['ადიშის მყინვარი', 'მყინვარი ადიშის', 'ადიშის']) expect(nameKey(n)).toBe('ადიშის');
    expect(nameKey('Adishi Glacier')).toBe('adishi');
    expect(nameKey(romanised('ადიშის') + ' mqinvari')).toBe('adishis');
  });
  it('the mountain called "Glacier peak" stays itself', () => {
    expect(nameKey('მყინვარწვერი')).toBe('მყინვარწვერი');
    expect(nameKey('მყინვარი')).toBe('მყინვარი');
  });
});
