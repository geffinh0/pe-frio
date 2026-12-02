// Filtro simples de palavrões: mascara com asteriscos em vez de recusar o texto
// (denúncia e moderação cuidam do resto).
const WORDS = [
  'porra', 'caralho', 'merda', 'puta', 'puto', 'foda', 'fdp', 'cacete', 'buceta', 'viado', 'bosta',
  'arrombado', 'babaca', 'idiota', 'otario', 'vagabundo', 'cuzao', 'desgraca', 'retardado',
];
const re = new RegExp(`(?<![a-z0-9])(?:${WORDS.join('|')})(?![a-z0-9])`, 'gi');

// Tira acentos mantendo uma letra por letra, para os índices baterem com o texto original.
const fold = (s: string) => Array.from(s, (ch) => ch.normalize('NFD').replace(/[̀-ͯ]/g, '')[0] ?? ch).join('');

export function maskProfanity(text: string): string {
  const chars = Array.from(text);
  const flat = fold(text);
  for (const m of flat.matchAll(re)) {
    const start = Array.from(flat.slice(0, m.index)).length;
    const len = Array.from(m[0]).length;
    for (let i = start; i < start + len; i++) chars[i] = '*';
  }
  return chars.join('');
}
