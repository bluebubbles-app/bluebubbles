// Sélecteur des aperçus vidéo, commun aux versions du site.
// Sans JavaScript, la page reste lisible et affiche l’état « vidéo en
// préparation » de la variante par défaut.
//
// Contrat HTML : #variantes (JSON), #selecteur (formulaire avec des boutons
// radio « era » et « color », ou un seul groupe « variante »), #ecran,
// #video, #attente. Éléments facultatifs : #attente-variante,
// #legende-titre, #legende-texte, #lecture, #copier, #commandes,
// #copie-statut.

const ERAS = {
  ios3: { name: 'iOS 3.0', year: '2009', text: 'Le relief et les bulles brillantes de 2009.' },
  ios17: { name: 'iOS 17', year: '2023', text: 'Le design plat de Messages en 2023.' },
  ios26: { name: 'iOS 26', year: '2025', text: 'Le Liquid Glass, la refonte de 2025.' },
};
const COLORS = { green: 'bulles vertes', blue: 'bulles bleues' };

const $ = (id) => document.getElementById(id);
const manifest = JSON.parse($('variantes').textContent);
const form = $('selecteur');
const screen = $('ecran');
const video = $('video');
const pending = $('attente');
const toggle = $('lecture');
const reducedMotion = window.matchMedia('(prefers-reduced-motion: reduce)');

let userPaused = reducedMotion.matches;
let inView = true;
let switchTimer = 0;

function currentId() {
  const data = new FormData(form);
  return data.get('variante') || `${data.get('era')}-${data.get('color')}`;
}

function selectId(id) {
  const [era, color] = id.split('-');
  if (form.elements.variante) form.elements.variante.value = id;
  else {
    form.elements.era.value = era;
    form.elements.color.value = color;
  }
}

function label(id) {
  const [era, color] = id.split('-');
  return `${ERAS[era].name}, ${COLORS[color]}`;
}

function setText(id, text) {
  const node = $(id);
  if (node) node.textContent = text;
}

function updateToggle() {
  if (toggle) toggle.textContent = video.paused ? 'Lecture' : 'Pause';
}

function playIfAllowed() {
  if (!video.hidden && !userPaused && inView) {
    video.play().catch(() => {}).finally(updateToggle);
  }
}

function setVideo(entry) {
  video.pause();
  video.replaceChildren();
  if (entry.mp4) video.append(Object.assign(document.createElement('source'), { src: entry.mp4, type: 'video/mp4' }));
  video.append(Object.assign(document.createElement('source'), { src: entry.webm, type: 'video/webm' }));
  if (entry.poster) video.poster = entry.poster;
  else video.removeAttribute('poster');
  video.preload = 'metadata';
  video.load();
}

function clearVideo() {
  video.pause();
  video.replaceChildren();
  video.removeAttribute('poster');
  video.preload = 'none';
  video.load();
}

function render(id, { animate = true } = {}) {
  const [era, color] = id.split('-');
  const entry = manifest[id];
  const ready = Boolean(entry && entry.status === 'ready');
  const root = document.documentElement;

  root.dataset.variant = id;
  root.dataset.era = era;
  root.dataset.color = color;
  root.dataset.ready = String(ready);
  setText('legende-titre', `${label(id)}.`);
  setText('legende-texte', ready ? ERAS[era].text : `${ERAS[era].text} Aperçu en préparation.`);
  setText('attente-variante', label(id));
  setText('legende-annee', ERAS[era].year);

  const apply = () => {
    if (ready) {
      setVideo(entry);
      video.setAttribute('aria-label', `Aperçu de BlueBubbles, ${label(id)}`);
      video.hidden = false;
      pending.hidden = true;
      if (toggle) toggle.hidden = false;
      playIfAllowed();
    } else {
      clearVideo();
      video.hidden = true;
      pending.hidden = false;
      if (toggle) toggle.hidden = true;
    }
    updateToggle();
    screen.classList.remove('is-switching');
  };

  window.clearTimeout(switchTimer);
  if (animate && !reducedMotion.matches) {
    screen.classList.add('is-switching');
    switchTimer = window.setTimeout(apply, 180);
  } else {
    apply();
  }
}

function syncUrl(id) {
  const url = new URL(window.location.href);
  url.searchParams.set('variante', id);
  history.replaceState(null, '', url);
}

// Variante demandée dans l’adresse, par exemple ?variante=ios17-blue
const requested = new URLSearchParams(window.location.search).get('variante');
if (requested && manifest[requested]) selectId(requested);

form.addEventListener('change', () => {
  const id = currentId();
  render(id);
  syncUrl(id);
});
form.addEventListener('submit', (event) => event.preventDefault());

if (toggle) {
  toggle.addEventListener('click', () => {
    if (video.paused) {
      userPaused = false;
      playIfAllowed();
    } else {
      userPaused = true;
      video.pause();
      updateToggle();
    }
  });
}
video.addEventListener('play', updateToggle);
video.addEventListener('pause', updateToggle);

// Pas de lecture hors de l’écran, pour la batterie et les données mobiles.
if ('IntersectionObserver' in window) {
  new IntersectionObserver(([item]) => {
    inView = item.isIntersecting;
    if (inView) playIfAllowed();
    else video.pause();
  }, { threshold: 0.25 }).observe(screen);
}

render(currentId(), { animate: false });

// Copie des commandes d’installation
const copyButton = $('copier');
if (copyButton && navigator.clipboard && window.isSecureContext) {
  copyButton.hidden = false;
  copyButton.addEventListener('click', async () => {
    try {
      await navigator.clipboard.writeText($('commandes').textContent);
      copyButton.textContent = 'Copié';
      setText('copie-statut', 'Commandes copiées dans le presse-papiers.');
    } catch {
      setText('copie-statut', 'La copie a échoué. Sélectionnez le texte manuellement.');
    }
    window.setTimeout(() => { copyButton.textContent = 'Copier'; }, 2000);
  });
}

// Version « premium » : la barre du navigateur suit l’époque choisie.
const THEME_COLORS = { ios3: '#dbe8f6', ios17: '#f5f5f7', ios26: '#0b1120' };
const themeMeta = document.querySelector('meta[name="theme-color"]');
const syncThemeColor = () => {
  themeMeta.content = THEME_COLORS[document.documentElement.dataset.era] || THEME_COLORS.ios26;
};
new MutationObserver(syncThemeColor).observe(document.documentElement, { attributes: true, attributeFilter: ['data-era'] });
syncThemeColor();
