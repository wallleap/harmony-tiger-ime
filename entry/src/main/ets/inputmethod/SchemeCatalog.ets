export interface ImeScheme {
  id: string;
  name: string;
  description: string;
  hasSentence: boolean;
  hasSplit: boolean;
  resources: string[];
}

export const DEFAULT_SCHEME_ID: string = 'tiger_sentence';

export const IME_SCHEMES: ImeScheme[] = [
  {
    id: 'wubi86',
    name: '五笔86',
    description: '五笔 86 字词 · 注释 / 拆分 / 拼音 / U 区',
    hasSentence: false,
    hasSplit: true,
    resources: ['main.tcd']
  },
  {
    id: 'wubi86_sentence',
    name: '五笔86整句',
    description: '五笔 86 整句 · 注释 / 拆分 / 拼音 / U 区',
    hasSentence: true,
    hasSplit: true,
    resources: ['main.tcd', 'main.tcd.sentence.tcd', 'main.tcd.supplement.tcd']
  },
  {
    id: 'tiger_char',
    name: '虎码单字',
    description: '虎码单字 · 注释 / 拆分 / 拼音 / U 区',
    hasSentence: false,
    hasSplit: true,
    resources: ['main.tcd']
  },
  {
    id: 'tiger_words',
    name: '虎码字词',
    description: '虎码字词 · 注释 / 拆分 / 拼音 / U 区',
    hasSentence: false,
    hasSplit: true,
    resources: ['main.tcd']
  },
  {
    id: 'tiger_sentence',
    name: '虎码整句',
    description: '虎码整句 · 注释 / 拆分 / 拼音 / U 区',
    hasSentence: true,
    hasSplit: true,
    resources: ['main.tcd', 'main.tcd.sentence.tcd', 'main.tcd.supplement.tcd']
  }
];

export function normalizeSchemeId(id: string): string {
  for (let index = 0; index < IME_SCHEMES.length; index++) {
    if (IME_SCHEMES[index].id === id) {
      return id;
    }
  }
  return DEFAULT_SCHEME_ID;
}

export function findScheme(id: string): ImeScheme {
  const normalized = normalizeSchemeId(id);
  for (let index = 0; index < IME_SCHEMES.length; index++) {
    if (IME_SCHEMES[index].id === normalized) {
      return IME_SCHEMES[index];
    }
  }
  return IME_SCHEMES[0];
}

export function schemeName(id: string): string {
  return findScheme(id).name;
}
