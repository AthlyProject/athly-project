// All copy for the Athly landing (pt-BR). Facts come from the athly-ios app.
export const site = {
  name: 'Athly',
  role: 'Plano de corrida com IA para iPhone',
  url: 'https://athlyproject.app', // assumption: the domain the app links to
  description:
    'Responda cinco perguntas e receba treinos de corrida para o seu nível. A Athly refaz cada semana com as corridas do Apple Health. 14 dias grátis.',
  // Fill appStoreId with the app's numeric App Store id (apps.apple.com/br/app/athly/id<ID>).
  // Until then every CTA falls back to an App Store search and no smart banner is emitted.
  appStoreId: '',
  get appStore() {
    return this.appStoreId
      ? `https://apps.apple.com/br/app/athly/id${this.appStoreId}`
      : 'https://apps.apple.com/br/search?term=athly';
  },
  //   // Fill with the App Store prices (e.g. 'R$ 29,90'). The FAQ shows them only when set.
  price: { monthly: 'R$ 29,90', yearly: 'R$ 199,90' },
  support: 'mailto:support@athlyproject.app', // from the app's SupportView
  privacy: '/privacy',
  terms: '/terms',
  cta: 'Começar meu plano grátis',
};

// The session the page runs. Minutes drive the strip's block widths and the clock.
export type Block = { id: string; kind: 'warm' | 'rep' | 'rec' | 'cool'; label: string; min: number; pace: string; bpm: number; km: number };
export const session: Block[] = [
  { id: 'aquecimento', kind: 'warm', label: 'Aquecimento', min: 10, pace: '6:40', bpm: 128, km: 1.5 },
  { id: 'tiro-1', kind: 'rep', label: 'Tiro 1 de 4', min: 2, pace: '5:10', bpm: 164, km: 0.4 },
  { id: 'rec-1', kind: 'rec', label: 'Recuperação', min: 1.5, pace: '7:30', bpm: 142, km: 0.2 },
  { id: 'tiro-2', kind: 'rep', label: 'Tiro 2 de 4', min: 2, pace: '5:08', bpm: 168, km: 0.4 },
  { id: 'rec-2', kind: 'rec', label: 'Recuperação', min: 1.5, pace: '7:30', bpm: 145, km: 0.2 },
  { id: 'tiro-3', kind: 'rep', label: 'Tiro 3 de 4', min: 2, pace: '5:06', bpm: 171, km: 0.4 },
  { id: 'rec-3', kind: 'rec', label: 'Recuperação', min: 1.5, pace: '7:30', bpm: 147, km: 0.2 },
  { id: 'tiro-4', kind: 'rep', label: 'Tiro 4 de 4', min: 2, pace: '5:04', bpm: 174, km: 0.4 },
  { id: 'desaquecimento', kind: 'cool', label: 'Desaquecimento', min: 8, pace: '6:55', bpm: 132, km: 1.2 },
];

export const week = [
  { d: 'SEG', name: 'Regenerativo', detail: '5 km', pace: '6:40', h: 0.42 },
  { d: 'TER', name: 'Descanso', detail: 'recuperação', pace: '', h: 0.06 },
  { d: 'QUA', name: 'Intervalado', detail: '4 × 400 m', pace: '5:08', h: 0.55, today: true },
  { d: 'QUI', name: 'Descanso', detail: 'recuperação', pace: '', h: 0.06 },
  { d: 'SEX', name: 'Ritmo', detail: '6 km', pace: '5:45', h: 0.6 },
  { d: 'SÁB', name: 'Descanso', detail: 'recuperação', pace: '', h: 0.06 },
  { d: 'DOM', name: 'Longão', detail: '12 km', pace: '6:30', h: 1 },
];

export const nextWeek = [0.46, 0.06, 0.6, 0.06, 0.64, 0.06, 1];

const { monthly, yearly } = site.price;
const priceLine = monthly && yearly ? ` Mensal ${monthly} ou anual ${yearly}.` : monthly ? ` O plano mensal custa ${monthly}.` : '';
export const faq = [
  { q: 'Preciso de relógio?', a: 'Não. O iPhone grava a corrida com GPS e dá os avisos por voz. Se você corre com Apple Watch, a corrida chega pelo Apple Health.' },
  { q: 'E se eu perder um treino?', a: 'A próxima semana é gerada a partir do que você fez. Treinos pulados entram no cálculo.' },
  { q: 'Quanto custa?', a: `Os 14 primeiros dias são grátis, com todos os recursos. Depois, assinatura mensal ou anual pela App Store, que você cancela nos ajustes da própria App Store.${priceLine}` },
  { q: 'Serve para quem está começando?', a: 'Sim. O questionário tem a opção “Nunca corri de forma consistente”, e o objetivo pode ser correr 4 km sem parar.' },
  { q: 'Posso apagar meus dados?', a: 'Sim. A exclusão da conta fica em Ajustes, dentro do app, e remove plano, treinos e histórico dos nossos servidores.' },
  { q: 'Que arquivos a Athly lê?', a: 'Corridas do Apple Health e arquivos FIT, TCX e GPX, os formatos que a maioria dos relógios de corrida exporta.' },
  { q: 'Em que idiomas a voz fala?', a: 'Português, inglês e alemão, seguindo o idioma do iPhone.' },
];
