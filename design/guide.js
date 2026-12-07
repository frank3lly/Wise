/* Design reference page: fit the two live frames without changing their
   internal viewport widths. The app behaves as 1440 × 900 and 390 × 844. */

const desktopShell = document.getElementById('desktopShell');
const desktopFrame = document.getElementById('desktopFrame');
const phoneShell = document.getElementById('phoneShell');
const phoneFrame = document.getElementById('phoneFrame');

function fitDesktop() {
  if (!desktopShell || !desktopFrame) return;
  const width = desktopShell.clientWidth;
  if (!width) return;
  const scale = width / 1440;
  desktopFrame.style.transform = `scale(${scale})`;
  desktopShell.style.height = `${30 + 900 * scale}px`;
}

function fitPhone() {
  if (!phoneShell || !phoneFrame) return;
  const width = phoneShell.clientWidth;
  if (!width) return;
  const scale = width / 390;
  phoneFrame.style.transform = `scale(${scale})`;
  phoneShell.style.height = `${844 * scale + 12}px`;
}

function fitFrames() {
  fitDesktop();
  fitPhone();
}

window.addEventListener('resize', fitFrames);
window.addEventListener('load', fitFrames);
setTimeout(fitFrames, 80);
setTimeout(fitFrames, 500);

/* highlight the section currently in view */
const navLinks = Array.from(document.querySelectorAll('.site-nav a'));
const sections = navLinks
  .map((link) => {
    const id = link.getAttribute('href');
    const section = document.querySelector(id);
    return section ? { link, section } : null;
  })
  .filter(Boolean);

function markCurrentSection() {
  const line = window.innerHeight * 0.24;
  let current = sections[0];
  for (const item of sections) {
    if (item.section.getBoundingClientRect().top <= line) current = item;
  }
  navLinks.forEach((link) => link.removeAttribute('aria-current'));
  if (current) current.link.setAttribute('aria-current', 'true');
}

let scrollTicking = false;
window.addEventListener('scroll', () => {
  if (scrollTicking) return;
  scrollTicking = true;
  requestAnimationFrame(() => {
    markCurrentSection();
    scrollTicking = false;
  });
});
markCurrentSection();
