#!/usr/bin/env node
// Exports the word data the Expo app already ships (src/data, data/*.tsv) into
// plain files the iOS app bundles, so both apps share one source of truth.
//
//   node --experimental-strip-types ios/scripts/export-lexicon.mjs
//
// Writes into ios/PapoCore/Sources/PapoCore/Resources/:
//   glossary.json  – Portuguese → English glosses (core words, verb conjugations, slang phrases)
//   pt_words.txt   – ~9k common Portuguese word forms (used to spot Portuguese in mixed input)
//   en_words.txt   – ~9k common English word forms
import fs from 'node:fs';
import os from 'node:os';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

const repoRoot = path.resolve(path.dirname(new URL(import.meta.url).pathname), '..', '..');
const outDir = path.join(repoRoot, 'ios', 'PapoCore', 'Sources', 'PapoCore', 'Resources');

const read = (...parts) => fs.readFileSync(path.join(repoRoot, ...parts), 'utf8');

// --- Load the TypeScript word data (type-stripped by Node, imports given explicit extensions).
const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'papo-lexicon-'));
fs.writeFileSync(path.join(tmp, 'words.ts'), read('src', 'data', 'words.ts'));
fs.writeFileSync(
  path.join(tmp, 'verbs.ts'),
  read('src', 'data', 'verbs.ts').replace("from './words'", "from './words.ts'") + '\nexport { VERBS };\n'
);
const words = await import(pathToFileURL(path.join(tmp, 'words.ts')).href);
const verbs = await import(pathToFileURL(path.join(tmp, 'verbs.ts')).href);
fs.rmSync(tmp, { recursive: true, force: true });

const glossary = new Map(); // pt (lowercase) -> { pt, en: string[], t?, l? }
const add = (pt, en, type, lemma) => {
  const key = pt.trim().toLocaleLowerCase();
  if (!key || !en) return;
  const entry = glossary.get(key) ?? { pt: key, en: [] };
  for (const meaning of en.split(' / ')) {
    const m = meaning.trim();
    if (m && !entry.en.includes(m) && entry.en.length < 3) entry.en.push(m);
  }
  if (type && !entry.t) entry.t = type;
  if (lemma && !entry.l && lemma !== key) entry.l = lemma;
  glossary.set(key, entry);
};

// 1) Core word list (ordered by frequency, so keep the rank for "starter words").
for (const word of words.getWordsForLanguage('pt')) {
  add(word.term, word.en, word.wordType);
  const entry = glossary.get(word.term.trim().toLocaleLowerCase());
  if (entry && entry.r === undefined) entry.r = Number(word.id);
}

// 2) Verbs: infinitives + every generated conjugated form, linked back to the infinitive.
for (const entry of verbs.VERBS) add(entry.inf, `to ${entry.en[0]}`, 'verb');
for (const word of verbs.getVerbDeckWords('pt')) {
  if (!word.id.startsWith('verb-')) continue;
  const lemma = (word.verbLabel ?? '').split(' · ')[1];
  const imperative = word.term.match(/^(?:você|vocês|nós):\s*(.+?)!$/);
  const form = imperative ? imperative[1] : word.term.replace(/^(?:que\s+)?(?:eu|ele|nós|eles)\s+/, '');
  add(form, word.en, 'verb', lemma);
}

// 3) Everyday WhatsApp phrases from the Expo app's phrase seed.
const phraseSource = read('src', 'lib', 'ptBrTranslation.ts');
const seedBlock = phraseSource.slice(phraseSource.indexOf('LOCAL_PHRASE_SEED'));
const seedBody = seedBlock.slice(seedBlock.indexOf('{') + 1, seedBlock.indexOf('};'));
for (const match of seedBody.matchAll(/^\s*'?([^':]+?)'?\s*:\s*(["'])(.*?)\2,?\s*$/gm)) {
  add(match[1], match[3], 'phrase');
}

const glossaryRows = [...glossary.values()]
  .sort((a, b) => a.pt.localeCompare(b.pt, 'pt'))
  .map((e) => ({
    pt: e.pt,
    en: e.en.join(' / '),
    ...(e.t ? { t: e.t } : {}),
    ...(e.l ? { l: e.l } : {}),
    ...(e.r !== undefined ? { r: e.r } : {}),
  }));

// --- Word lists from the frequency-family TSVs, most frequent first (line number = rank).
// Both lists come from subtitle corpora and contain some words of the other language,
// so the app compares ranks rather than trusting plain membership.
const familyWords = (file) => {
  const set = new Set(); // insertion order = frequency rank
  for (const line of read('data', file).split(/\r?\n/).slice(1)) {
    const [, headword = '', members = ''] = line.split('\t');
    for (const w of [headword, ...members.split('|')]) {
      const word = w.trim().toLocaleLowerCase();
      if (word && /^[\p{L}'-]+$/u.test(word)) set.add(word);
    }
  }
  return set;
};
const ptWords = familyWords('pt_families_top8000.tsv');
for (const row of glossaryRows) if (!row.pt.includes(' ')) ptWords.add(row.pt);
const enWords = familyWords('en_families_top8000.tsv');

fs.mkdirSync(outDir, { recursive: true });
fs.writeFileSync(
  path.join(outDir, 'glossary.json'),
  '[\n' + glossaryRows.map((row) => JSON.stringify(row)).join(',\n') + '\n]\n'
);
fs.writeFileSync(path.join(outDir, 'pt_words.txt'), [...ptWords].join('\n') + '\n');
fs.writeFileSync(path.join(outDir, 'en_words.txt'), [...enWords].join('\n') + '\n');

console.log(
  `glossary.json: ${glossaryRows.length} entries, pt_words.txt: ${ptWords.size}, en_words.txt: ${enWords.size}`
);
