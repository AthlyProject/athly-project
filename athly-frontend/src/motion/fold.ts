// Finale: the session's blocks leave the strip's proportions and fold into Wednesday's column,
// while the other days of next week rise. Scrubbed; final state under reduced motion.
import { gsap } from 'gsap';
import { onPage, prefersReducedMotion } from '../engine';

const H: Record<string, number> = { warm: 0.55, rep: 1, rec: 0.34, cool: 0.46 };

export function startFold() {
  onPage(() => {
    const chart = document.querySelector<HTMLElement>('[data-weekchart]');
    if (!chart) return;
    const blocks = [...chart.querySelectorAll<HTMLElement>('[data-fold]')];
    const today = chart.querySelector<HTMLElement>('.weekchart__day.is-today .weekchart__bar')!;
    const others = [...chart.querySelectorAll<HTMLElement>('.weekchart__day:not(.is-today) .weekchart__bar')];
    const mins = blocks.map((b) => +b.dataset.min!);
    const sum = mins.reduce((a, b) => a + b, 0);
    const kinds = blocks.map((b) => b.className.replace('k-', ''));
    const gap = 2;
    // start: the strip, laid across the chart's foot
    const start = (k: number) => {
      const W = chart.clientWidth - gap * (blocks.length - 1);
      const x = mins.slice(0, k).reduce((a, b) => a + b, 0) / sum * W + gap * k;
      return { x, w: (mins[k] / sum) * W, h: 34 * H[kinds[k]] };
    };
    // end: one stacked bar in Wednesday's column, each block's height in proportion to its minutes
    const end = (k: number) => {
      const c = chart.getBoundingClientRect(), t = today.getBoundingClientRect();
      const below = mins.slice(0, k).reduce((a, b) => a + b, 0) / sum * t.height;
      return { x: t.left - c.left, y: -below, w: t.width, h: (mins[k] / sum) * t.height - 1 };
    };
    if (prefersReducedMotion()) {
      blocks.forEach((b, k) => { const e = end(k); gsap.set(b, { x: e.x, y: e.y, scaleX: e.w / 100, scaleY: e.h / 100, transformOrigin: '0 100%' }); });
      return;
    }
    const tl = gsap.timeline({
      scrollTrigger: { trigger: chart, start: 'top 90%', end: 'bottom 75%', scrub: 0.5, invalidateOnRefresh: true },
    });
    blocks.forEach((b, k) => {
      tl.fromTo(b,
        { x: () => start(k).x, y: 0, scaleX: () => start(k).w / 100, scaleY: () => start(k).h / 100, transformOrigin: '0 100%' },
        { x: () => end(k).x, y: () => end(k).y, scaleX: () => end(k).w / 100, scaleY: () => end(k).h / 100, ease: 'power2.inOut', duration: 1 }, k * 0.03);
    });
    const note = chart.querySelector('[data-fold-note]');
    if (note) tl.fromTo(note, { autoAlpha: 0, y: 8 }, { autoAlpha: 1, y: 0, duration: 0.3 }, 0.95);
    tl.fromTo(others, { scaleY: 0 }, { scaleY: 1, ease: 'expo.out', duration: 0.8, stagger: 0.05 }, 0.35);
  });
}
