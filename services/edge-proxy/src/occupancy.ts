/** One area's live count parsed from a venue page. */
export interface AreaCount {
  area: string;
  count: number;
  capacity: number;
}

const ENTITIES: Record<string, string> = { '&nbsp;': ' ', '&amp;': '&', '&lt;': '<', '&gt;': '>' };

/** Strip tags/entities and collapse whitespace. */
export function htmlToText(html: string): string {
  return html
    .replace(/<script[\s\S]*?<\/script>/gi, ' ')
    .replace(/<style[\s\S]*?<\/style>/gi, ' ')
    .replace(/<[^>]+>/g, '')
    .replace(/&[a-z]+;/gi, (e) => ENTITIES[e.toLowerCase()] ?? ' ')
    .replace(/\s+/g, ' ');
}

/**
 * Parses "健身房55人 / 容納100人" / "游泳池46人/ 容留250人" style counters used
 * by Taipei sports-center sites. Returns [] when the page has no counters
 * (e.g. JS-rendered shells), so callers can mark the venue unavailable.
 */
export function parseOccupancy(html: string): AreaCount[] {
  const text = htmlToText(html);
  const re = /(健身房|游泳池|體適能中心|飛輪教室|溜冰場)\s*[:：]?\s*(\d{1,4})\s*人\s*[/／]\s*容[留納纳]\s*(\d{1,4})\s*人/g;
  const out: AreaCount[] = [];
  const seen = new Set<string>();
  for (const m of text.matchAll(re)) {
    const area = m[1]!;
    if (seen.has(area)) continue;
    seen.add(area);
    const count = Number(m[2]);
    const capacity = Number(m[3]);
    if (capacity > 0 && count <= capacity * 2) out.push({ area, count, capacity });
  }
  return out;
}
