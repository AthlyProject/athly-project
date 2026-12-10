// The concept driver. One variable, the session time in minutes (from scroll, or pinned by a
// page), feeds the strip, the clocks, the readouts, the voice cue and the UI tone.
import { gsap } from 'gsap';
import { ScrollTrigger } from 'gsap/ScrollTrigger';
import { onPage, onScroll, prefersReducedMotion, isMobile } from '../engine';
import { session } from '../data/site';
import { idle } from './idle';

const cum: number[] = [];
session.reduce((a, b, i) => { cum[i] = a; return a + b.min; }, 0);
const cumKm: number[] = [];
session.reduce((a, b, i) => { cumKm[i] = a; return a + b.km; }, 0);
const total = cum[cum.length - 1] + session[session.length - 1].min;

let sections: HTMLElement[] = [];
let finale: HTMLElement | null = null;
let pinned: string | null = null;
let heroPin: ScrollTrigger | null = null; // while set, the hero's warm-up follows the pin, not the rect
let current = { i: 0, local: 0 };
let lastI = -1;
let cueTimer: gsap.core.Tween | null = null;
let cueOn = false;
const $ = <T extends HTMLElement>(s: string) => document.querySelector<T>(s);

const mmss = (min: number) => {
  const s = Math.max(0, Math.round(min * 60));
  return `${String(Math.floor(s / 60)).padStart(2, '0')}:${String(s % 60).padStart(2, '0')}`;
};
const km = (v: number) => v.toFixed(2).replace('.', ',');
const cueText = (i: number) => {
  const b = session[i];
  if (b.kind === 'rep') return `“${b.label}. 400 metros.”`;
  if (b.kind === 'rec') return '“Recuperação. 90 segundos.”';
  if (b.kind === 'warm') return '“Aquecimento. 10 minutos.”';
  return '“Desaquecimento. 8 minutos.”';
};

function setText(el: HTMLElement | null, v: string) { if (el && el.textContent !== v) el.textContent = v; }

function apply(i: number, local: number, drift = 0) {
  current = { i, local };
  const b = session[i];
  const t = cum[i] + local * b.min;
  document.querySelectorAll<HTMLElement>('[data-s-block] i').forEach((el, j) => {
    const v = j < i ? 1 : j === i ? local : 0;
    el.style.transform = `scaleX(${v})`;
  });
  if (!cueOn) setText($('[data-s-label]'), pinned === 'livre' ? 'Corrida livre' : b.label);
  const clock = mmss(pinned === 'livre' ? 0 : t);
  setText($('[data-s-clock]'), clock);
  setText($('[data-hero-clock]'), clock);
  setText($('[data-split-time]'), clock);
  setText($('[data-s-km]'), km(pinned === 'livre' ? 0 : cumKm[i] + local * b.km));
  // the app screen in the hero runs the same session
  setText($('[data-p-km]'), km(cumKm[i] + local * b.km));
  setText($('[data-p-seg]'), b.label);
  setText($('[data-p-left]'), `${mmss((1 - local) * b.min)} restante`);
  const pf = $('[data-p-fill]'); if (pf) pf.style.transform = `scaleX(${local})`;
  const [pm, ps] = b.pace.split(':').map(Number);
  const paceSec = pm * 60 + ps;
  const p = Math.round(paceSec + drift * 3);
  setText($('[data-s-pace]'), pinned === 'livre' ? '--:--' : `${Math.floor(p / 60)}:${String(p % 60).padStart(2, '0')}`);
  setText($('[data-p-pace]'), `${Math.floor(p / 60)}:${String(p % 60).padStart(2, '0')}`);
  setText($('[data-s-bpm]'), pinned === 'livre' ? '--' : String(Math.round(b.bpm + drift * 2)));
  setText($('[data-p-bpm]'), String(Math.round(b.bpm + drift * 2)));
  if (lastI !== -1 && i !== lastI && !pinned) showCue(i);
  lastI = i;
}

function showCue(i: number) {
  // The coach's line replaces the strip label for a moment: it never floats over the copy.
  const el = $('[data-s-label]');
  if (!el || prefersReducedMotion()) return;
  cueOn = true;
  el.textContent = isMobile() ? session[i].label : cueText(i);
  el.classList.add('is-cue');
  cueTimer?.kill();
  cueTimer = gsap.delayedCall(2.4, () => {
    cueOn = false;
    el.classList.remove('is-cue');
    el.textContent = session[current.i].label;
  });
}

function read() {
  if (pinned) return;
  const mid = innerHeight * 0.5;
  let idx = 0, local = 0;
  for (let k = 0; k < sections.length; k++) {
    const r = sections[k].getBoundingClientRect();
    if (k === 0) { local = heroPin ? heroPin.progress : gsap.utils.clamp(0, 1, -r.top / Math.max(1, r.height - mid)); continue; }
    if (r.top <= mid) { idx = k; local = gsap.utils.clamp(0, 1, (mid - r.top) / r.height); }
  }
  const id = sections[idx]?.dataset.block;
  const i = Math.max(0, session.findIndex((s) => s.id === id));
  apply(i, local);
  // tone for the header (what is under it) and the strip (what is under it)
  const toneAt = (y: number) => {
    for (const el of document.elementsFromPoint(innerWidth / 2, y)) {
      const sec = el.closest<HTMLElement>('main [data-tone]');
      if (sec) return sec.dataset.tone || 'rest';
    }
    return 'rest';
  };
  document.documentElement.dataset.tone = toneAt(40);
  const strip = $('.strip');
  if (strip) strip.dataset.tone = toneAt(innerHeight - 8);
  if (finale) document.documentElement.classList.toggle('at-finale', finale.getBoundingClientRect().top < innerHeight * 0.55);
}

export function startSession() {
  onScroll(read);
  onPage(() => {
    sections = [...document.querySelectorAll<HTMLElement>('[data-block]')];
    finale = $('[data-finale]');
    pinned = $('main')?.dataset.state || null;
    lastI = -1;
    cueOn = false; cueTimer?.kill(); $('[data-s-label]')?.classList.remove('is-cue');
    document.documentElement.classList.remove('at-finale');
    if (pinned) {
      const i = session.findIndex((s) => s.id === pinned);
      apply(i < 0 ? 0 : i, i < 0 ? 0 : 1);
      document.documentElement.dataset.tone = 'rest';
      const strip = $('.strip'); if (strip) strip.dataset.tone = 'rest';
    } else {
      pinHero();
      requestAnimationFrame(read);
    }
    // one CTA at a time: the strip's button waits until the hero's has scrolled away
    const heroCta = $('.hero__act .btn');
    const html = document.documentElement;
    let io: IntersectionObserver | null = null;
    if (heroCta) {
      io = new IntersectionObserver(([e]) => html.classList.toggle('cta-in-view', e.isIntersecting));
      io.observe(heroCta);
    }
    // idle: the live readouts breathe while the session runs, the voice waves pulse in view
    const waves = [...document.querySelectorAll<HTMLElement>('.cue__wave i')];
    const colon = $('[data-hero-clock]');
    const tick = () => {
      if (!idle.on) return;
      const d = Math.sin(idle.t * 1.4) + idle.x * 0.8;
      if (!pinned) apply(current.i, current.local, d);
      waves.forEach((w, k) => { w.style.transform = `scaleY(${0.55 + 0.45 * Math.abs(Math.sin(idle.t * 2.2 + k * 0.9))})`; });
      if (colon) colon.style.opacity = String(0.75 + 0.25 * Math.cos(idle.t * Math.PI));
    };
    gsap.ticker.add(tick);
    return () => { gsap.ticker.remove(tick); sections = []; finale = null; heroPin = null; io?.disconnect(); html.classList.remove('cta-in-view'); };
  });
}

// The hold: the page stops at the hero while the phone runs the warm-up (00:00 → 10:00, the bar
// fills), then lets go. Desktop holds the whole hero with the copy stepped back; phones hold the
// phone itself, centred. Reduced motion keeps a normal scroll.
function pinHero() {
  const hero = $('#aquecimento');
  const phone = $('.hero__phone');
  const device = $('.hero__phone .iphone');
  const copy = [...document.querySelectorAll<HTMLElement>('.hero__h1, .hero__lead')];
  if (!hero || !phone || !device || prefersReducedMotion()) return;
  const desktop = !isMobile();
  const tl = gsap.timeline({
    defaults: { ease: 'none' },
    scrollTrigger: {
      trigger: desktop ? hero : phone,
      // a hero taller than the window holds once its foot is in view, so the phone is never cut
      start: () => (desktop ? (hero.offsetHeight > innerHeight ? 'bottom bottom' : 'top top') : 'center center'),
      end: () => `+=${Math.round(innerHeight * (desktop ? 1.4 : 0.55))}`,
      pin: true,
      scrub: true,
      invalidateOnRefresh: true,
      onUpdate: read,
    },
  });
  heroPin = tl.scrollTrigger!;
  // step in, hold while the clock runs, step back as the page lets go
  tl.to(device, { scale: desktop ? 1.06 : 1.03, duration: 0.15, ease: 'power2.out' }, 0)
    .to(device, { scale: 1, duration: 0.12, ease: 'power2.in' }, 0.88);
  if (desktop && copy.length) {
    tl.to(copy, { autoAlpha: 0.28, filter: 'blur(2px)', duration: 0.15, ease: 'power2.out' }, 0)
      .to(copy, { autoAlpha: 1, filter: 'blur(0px)', duration: 0.12, ease: 'power2.in' }, 0.88);
  }
  tl.set({}, {}, 1); // timeline length = 1, so positions above read as fractions of the hold
}
