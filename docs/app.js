const showcase = document.querySelector('.showcase');
const eraButtons = document.querySelectorAll('[data-era-button]');
const colorButton = document.querySelector('.color-control');
const colorLabel = document.querySelector('.color-label');
const scrollBehavior = window.matchMedia('(prefers-reduced-motion: reduce)').matches
  ? 'auto'
  : 'smooth';

for (const button of eraButtons) {
  button.addEventListener('click', () => {
    showcase.dataset.era = button.dataset.eraButton;
    for (const option of eraButtons) {
      const active = option === button;
      option.classList.toggle('is-active', active);
      option.setAttribute('aria-pressed', String(active));
    }
    showcase.scrollIntoView({ behavior: scrollBehavior, block: 'center' });
  });
}

colorButton.addEventListener('click', () => {
  const blue = showcase.dataset.color !== 'blue';
  showcase.dataset.color = blue ? 'blue' : 'green';
  colorButton.setAttribute('aria-pressed', String(blue));
  colorButton.classList.toggle('is-blue', blue);
  colorLabel.textContent = blue ? 'Bleu' : 'Vert';
  showcase.scrollIntoView({ behavior: scrollBehavior, block: 'center' });
});
