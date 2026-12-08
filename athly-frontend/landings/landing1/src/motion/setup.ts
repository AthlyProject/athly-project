// Global motion: the block-change transition, the session driver, the fold, the CTA fill.
import { gsap } from 'gsap';
import { setTransition, ease } from '../engine';
import { startIdle } from './idle';
import { startSession } from './session';
import { startFold } from './fold';

export function setupMotion() {
  // Page change = a block change: the sky bar rises from the strip and covers the page,
  // showing the split time, then lifts off the next page.
  setTransition({
    leave: (c) => gsap.timeline()
      .set(c, { autoAlpha: 1 })
      .fromTo(c.querySelector('.curtain__panel'), { clipPath: 'inset(100% 0% 0% 0%)' }, { clipPath: 'inset(0% 0% 0% 0%)', duration: 0.75, ease: ease.inOut })
      .fromTo(c.querySelector('.curtain__split'), { yPercent: 120 }, { yPercent: 0, duration: 0.5, ease: ease.out }, 0.35),
    enter: (c) => gsap.timeline()
      .to(c.querySelector('.curtain__split'), { yPercent: -120, duration: 0.4, ease: ease.inOut })
      .to(c.querySelector('.curtain__panel'), { clipPath: 'inset(0% 0% 100% 0%)', duration: 0.8, ease: ease.inOut }, 0.1)
      .set(c, { autoAlpha: 0 }),
  });
  startIdle();
  startSession();
  startFold();
}
