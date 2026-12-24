import { UP_DISTRICTS } from './districts.js';
import { getLang, onLangChange, setLang, t } from './i18n.js';
import { previewModel, signupHref } from './preview.js';

const baseUrl = (document.body.dataset.pharmaUrl || 'https://pharma.maneeo.shop').replace(/\/$/, '');
const displayHost = baseUrl.replace(/^https?:\/\//, '');

const nameInput = document.getElementById('shop-name-input');
const districtSelect = document.getElementById('shop-district-select');
const primaryCta = document.getElementById('hero-cta');
const closeCta = document.getElementById('close-cta');

const phoneNameEl = document.getElementById('preview-phone-name');
const phoneDistrictEl = document.getElementById('preview-phone-district');
const phoneExampleTag = document.getElementById('preview-example-tag');
const signNameEl = document.getElementById('preview-sign-name');
const signUrlEl = document.getElementById('preview-sign-url');
const updatedTextEl = document.getElementById('preview-updated-text');
const placeholderStockRows = [...document.querySelectorAll('[data-placeholder-stock]')];
const sampleVals = [...document.querySelectorAll('[data-sample-val]')];
const sampleStockRows = [...document.querySelectorAll('[data-sample-stock]')];
for (const v of sampleVals) v.dataset.sample = v.textContent;
const signQrBox = document.getElementById('preview-sign-qr');

let qrcodeFactory = null;
let qrLoading = false;
let lastQrTarget = '';

function populateDistricts(lang) {
  if (!districtSelect) return;
  const previous = districtSelect.value;
  districtSelect.textContent = '';

  const placeholder = document.createElement('option');
  placeholder.value = '';
  placeholder.textContent = t('landing.districtPlaceholder', {}, lang);
  districtSelect.appendChild(placeholder);

  for (const d of UP_DISTRICTS) {
    const opt = document.createElement('option');
    opt.value = d.en;
    opt.textContent = lang === 'hi' ? `${d.hi} (${d.en})` : d.en;
    districtSelect.appendChild(opt);
  }
  if (previous) {
    districtSelect.value = previous;
  }
}

function renderQr(url) {
  if (!qrcodeFactory || !signQrBox || url === lastQrTarget) return;
  try {
    const qr = qrcodeFactory(0, 'M');
    qr.addData(url);
    qr.make();
    // Output is generated strictly by the vendored QR library, never raw user HTML.
    signQrBox.innerHTML = qr.createSvgTag({ cellSize: 2, margin: 2, scalable: true });
    lastQrTarget = url;
  } catch {
    // Keep previous QR if encoding fails
  }
}

function loadQrLibAndRender(targetUrl) {
  if (qrcodeFactory) {
    renderQr(targetUrl);
    return;
  }
  if (qrLoading) return;
  qrLoading = true;
  import('../vendor/qrcode-2.0.4.js')
    .then((mod) => {
      qrcodeFactory = mod.default || mod.qrcode;
      const model = previewModel(nameInput?.value || '', districtSelect?.value || '', getLang());
      renderQr(previewQrUrl(model));
    })
    .catch(() => {
      qrLoading = false;
    });
}

// Only the example shop's QR shows a /p/ address; a typed name's code is
// not known yet, so its QR opens this site instead of an address that
// does not exist.
function previewQrUrl(model) {
  return model.isExample ? `${baseUrl}/p/${model.addressHint}` : `${baseUrl}/`;
}

// "Lucknow, Uttar Pradesh", or in Hindi "लखनऊ, उत्तर प्रदेश".
function districtLine(district, lang) {
  const state = lang === 'hi' ? 'उत्तर प्रदेश' : 'Uttar Pradesh';
  if (!district) return state;
  const match = lang === 'hi' ? UP_DISTRICTS.find((d) => d.en === district) : null;
  return `${match ? match.hi : district}, ${state}`;
}

function updatePreview(fromUser = false) {
  const lang = getLang();
  const rawName = nameInput?.value || '';
  const rawDistrict = districtSelect?.value || '';
  const model = previewModel(rawName, rawDistrict, lang);

  // A typed name is the visitor's own shop: show placeholders shaped like
  // their licence, pharmacist and stock, never another pharmacy's real-looking
  // details under their name.
  const pending = !model.isExample;
  if (phoneNameEl) phoneNameEl.textContent = model.name;
  if (phoneDistrictEl) {
    phoneDistrictEl.textContent = districtLine(model.district, lang);
  }
  if (signNameEl) signNameEl.textContent = model.name;
  for (const v of sampleVals) {
    v.textContent = pending ? t(v.dataset.placeholder, {}, lang) : v.dataset.sample;
    v.classList.toggle('is-placeholder', pending);
  }
  for (const row of sampleStockRows) row.hidden = pending;
  for (const row of placeholderStockRows) row.hidden = !pending;
  if (updatedTextEl) {
    updatedTextEl.textContent = t(pending ? 'landing.stockUpdatedWeekly' : 'landing.stockUpdatedToday', {}, lang);
  }

  // The shop's real address is its name part plus a code made at sign-up;
  // the preview shows the code as dots.
  const fullUrl = previewQrUrl(model);
  if (signUrlEl) signUrlEl.textContent = `${displayHost}/p/${model.addressHint}`;

  if (phoneExampleTag) {
    phoneExampleTag.hidden = !model.isExample;
  }

  const href = signupHref(rawName, rawDistrict);
  if (primaryCta) primaryCta.setAttribute('href', href);
  if (closeCta) closeCta.setAttribute('href', href);

  if (fromUser) {
    loadQrLibAndRender(fullUrl);
  } else if (qrcodeFactory) {
    renderQr(fullUrl);
  }
}

function wireWhatsappLinks() {
  const waHref = (document.body.dataset.whatsapp || '').trim();
  for (const link of document.querySelectorAll('[data-whatsapp-link]')) {
    if (waHref) {
      link.setAttribute('href', waHref);
      link.hidden = false;
    } else {
      link.hidden = true;
    }
  }
}

function wireLangToggles() {
  for (const btn of document.querySelectorAll('[data-lang-btn]')) {
    btn.addEventListener('click', () => {
      const next = btn.getAttribute('data-lang-btn');
      if (next) setLang(next);
    });
  }
}

function init() {
  wireWhatsappLinks();
  wireLangToggles();

  const initialLang = getLang();
  populateDistricts(initialLang);
  setLang(initialLang);
  updatePreview(false);

  onLangChange((nextLang) => {
    populateDistricts(nextLang);
    updatePreview(false);
  });

  if (nameInput) {
    nameInput.addEventListener('input', () => updatePreview(true));
  }
  if (districtSelect) {
    districtSelect.addEventListener('change', () => updatePreview(true));
  }

  // Lazy-load the QR library on idle if the user hasn't typed yet.
  const idleLoad = () => {
    const model = previewModel(nameInput?.value || '', districtSelect?.value || '', getLang());
    loadQrLibAndRender(previewQrUrl(model));
  };
  if (typeof window.requestIdleCallback === 'function') {
    window.requestIdleCallback(idleLoad, { timeout: 2500 });
  } else {
    window.setTimeout(idleLoad, 1500);
  }
}

init();
