import { normaliseName } from '../validate';

// Names of mountains as students write them, told apart from the words around them.

/** Words that say what the thing is, not which one. */
const KINDS = new Set(['მთა', 'მ', 'მწვერვალი', 'პიკი', 'mount', 'mt', 'mountain', 'peak', 'mta', 'mtsvervali', 'მყინვარი', 'glacier', 'mqinvari', 'ქედი', 'range', 'ridge', 'kedi', 'qedi']);

/** The name without case, spaces, signs and the word "mount"; empty when there is nothing to compare. */
export function nameKey(name: string): string {
  const words = name.normalize('NFKC').toLowerCase().split(/[^\p{L}\p{N}]+/u).filter(Boolean);
  const own = words.filter((w) => !KINDS.has(w));
  return normaliseName((own.length ? own : words).join(''));
}

const LATIN: Record<string, string> = {
  ა: 'a', ბ: 'b', გ: 'g', დ: 'd', ე: 'e', ვ: 'v', ზ: 'z', თ: 't', ი: 'i', კ: 'k', ლ: 'l', მ: 'm', ნ: 'n', ო: 'o', პ: 'p', ჟ: 'zh', რ: 'r',
  ს: 's', ტ: 't', უ: 'u', ფ: 'p', ქ: 'k', ღ: 'gh', ყ: 'q', შ: 'sh', ჩ: 'ch', ც: 'ts', ძ: 'dz', წ: 'ts', ჭ: 'ch', ხ: 'kh', ჯ: 'j', ჰ: 'h',
};

/** A Georgian key in Latin letters by Georgia's national system of 2002, without its apostrophes. */
export const romanised = (key: string) => [...key].map((c) => LATIN[c] ?? c).join('');

/** One letter changed, missing or added. Short names are too alike for that. */
export function sameButOneLetter(name: string, given: string): boolean {
  const [a, b] = [[...name], [...given]];
  if (Math.min(a.length, b.length) < 5 || Math.abs(a.length - b.length) > 1) return false;
  let start = 0;
  while (start < a.length && start < b.length && a[start] === b[start]) start++;
  let end = 0;
  while (end < a.length - start && end < b.length - start && a[a.length - 1 - end] === b[b.length - 1 - end]) end++;
  return Math.max(a.length, b.length) - start - end <= 1;
}
