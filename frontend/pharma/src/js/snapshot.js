import { daysSince, isStale } from './format.js';

/**
 * Extract the single slug segment from `/p/<slug>`.
 * `/p/sharma-medical` -> 'sharma-medical'
 * `/p/` or `/p/a/b`   -> null
 */
export function slugFromPath(pathname) {
  if (typeof pathname !== 'string') {
    return null;
  }
  const m = pathname.match(/^\/p\/([^/]+)$/);
  if (!m) {
    return null;
  }
  try {
    const slug = decodeURIComponent(m[1]).trim();
    return slug || null;
  } catch {
    return null;
  }
}

/**
 * Build the replacement `/p/<currentSlug><search><hash>` path when the API
 * returns a different current slug than the one requested.
 * Returns null if the slug is unchanged or missing.
 */
export function canonicalPathForSlug(requestedSlug, currentSlug, search = '', hash = '') {
  if (typeof currentSlug !== 'string' || !currentSlug) {
    return null;
  }
  if (currentSlug === requestedSlug) {
    return null;
  }
  return `/p/${encodeURIComponent(currentSlug)}${search || ''}${hash || ''}`;
}

const LICENCE_LABELS = {
  form_20: 'Form 20',
  form_21: 'Form 21',
  form_20b: 'Form 20B',
  form_21b: 'Form 21B',
  form_20c: 'Form 20C',
  form_20f: 'Form 20F',
};

export function licenceTypeLabel(code) {
  if (!code) return '—';
  return LICENCE_LABELS[code] || String(code).replace(/_/g, ' ').toUpperCase();
}

function asNullableInt(value) {
  if (value === null || value === undefined) return null;
  const n = Number(value);
  return Number.isFinite(n) ? Math.trunc(n) : null;
}

/**
 * Normalize either a PublicPageResponse ({ slug, published_at, stock_verified_at, snapshot })
 * or a raw snapshot object into the single view model consumed by the public page and preview.
 * This is the only place that reads snapshot fields.
 */
export function viewModel(payload, now = new Date()) {
  const isEnvelope = payload && typeof payload === 'object' && payload.snapshot && typeof payload.snapshot === 'object';
  const snap = isEnvelope ? payload.snapshot : payload || {};
  const premises = snap.premises && typeof snap.premises === 'object' ? snap.premises : {};

  const stockVerifiedAt = isEnvelope ? (payload.stock_verified_at ?? null) : (payload?.stock_verified_at ?? null);
  const publishedAt = isEnvelope ? (payload.published_at ?? null) : (payload?.published_at ?? null);
  const ruleId = typeof snap.rule_id === 'string' ? snap.rule_id : '';

  const rawStock = Array.isArray(snap.stock) ? snap.stock : [];
  const hasHospitalPricing = rawStock.some(
    (item) => item && (Object.prototype.hasOwnProperty.call(item, 'ptr') || Object.prototype.hasOwnProperty.call(item, 'ptc'))
  );
  const isHospital =
    ruleId.includes('hospital') || premises.pharmacy_type === 'hospital' || hasHospitalPricing;

  const header = {
    name: typeof premises.name === 'string' ? premises.name : '',
    address: typeof premises.address === 'string' ? premises.address : null,
    district: typeof premises.district === 'string' ? premises.district : null,
    contactPhone: typeof premises.contact_phone === 'string' ? premises.contact_phone : null,
    stockVerifiedAt,
  };

  const licences = (Array.isArray(snap.licences) ? snap.licences : []).map((lic) => ({
    licenceType: lic?.licence_type ?? null,
    licenceLabel: licenceTypeLabel(lic?.licence_type),
    number: lic?.number ?? '',
    holderName: lic?.holder_name ?? null,
    validUntil: lic?.valid_until ?? null,
  }));

  const pharmacists = (Array.isArray(snap.pharmacists) ? snap.pharmacists : []).map((ph) => ({
    name: ph?.name ?? '',
    registrationNumber: ph?.registration_number ?? '',
    council: ph?.council ?? null,
    photo: ph?.photo ?? null,
  }));

  const medicines = rawStock.map((m) => ({
    brand_name: m?.brand_name ?? '',
    generic_name: m?.generic_name ?? null,
    strength: m?.strength ?? null,
    dosage_form: m?.dosage_form ?? null,
    manufacturer: m?.manufacturer ?? null,
    pack_size: m?.pack_size ?? null,
    unit: m?.unit ?? null,
    quantity: asNullableInt(m?.quantity),
    ptr: asNullableInt(m?.ptr),
    ptc: asNullableInt(m?.ptc),
  }));

  const priceLists = (Array.isArray(snap.price_lists) ? snap.price_lists : []).map((pl) => ({
    manufacturer: pl?.manufacturer ?? '',
    title: pl?.title ?? null,
    versionLabel: pl?.version_label ?? null,
    effectiveFrom: pl?.effective_from ?? null,
    file: pl?.file ?? null,
  }));

  const staleFlag = isStale(stockVerifiedAt, now, 7);
  const staleDays = daysSince(stockVerifiedAt, now);

  return {
    header,
    licences,
    pharmacists,
    medicines,
    priceLists,
    isHospital,
    stale: { is: staleFlag, days: staleDays },
    publishedAt,
    stockVerifiedAt,
  };
}
