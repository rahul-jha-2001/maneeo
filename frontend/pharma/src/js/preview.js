const EXAMPLE_NAME = 'Sharma Medical Store';
const EXAMPLE_DISTRICT = 'Lucknow';

function cleanSpaces(value) {
  return String(value ?? '')
    .trim()
    .replace(/\s+/g, ' ');
}

// Mirrors make_slug in pharma/backend/src/premises/slugs.py: the readable
// part of the shop's address. The backend adds "-" and a random six-character
// code (new_slug), which the preview can't know, so it shows dots for it.
const RESERVED_SLUGS = new Set(['app', 'api', 'p', 'admin', 'www', 'static', 'assets', 'health']);
const SLUG_PATTERN = /^[a-z0-9](?:[a-z0-9-]{1,58}[a-z0-9])$/;
const NAME_PART_MAX = 53; // 60 - "-" - six-character code
const CODE_PLACEHOLDER = '••••••';
const EXAMPLE_ADDRESS = 'sharma-medical-store-k3x9q2';

export function slugFor(name) {
  const ascii = String(name ?? '')
    .normalize('NFKD')
    .replace(/[^\x00-\x7F]/g, '');
  const slug = ascii
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '')
    .slice(0, NAME_PART_MAX)
    .replace(/-+$/, '');
  if (slug.length < 3 || RESERVED_SLUGS.has(slug) || !SLUG_PATTERN.test(slug)) return 'pharmacy';
  return slug;
}

/**
 * Pure preview model for the landing page's live shop-name preview.
 */
export function previewModel(name, district, _lang = 'en') {
  const cleanName = cleanSpaces(name);
  const cleanDistrict = cleanSpaces(district);

  if (!cleanName) {
    return {
      name: EXAMPLE_NAME,
      district: cleanDistrict || EXAMPLE_DISTRICT,
      isExample: true,
      slugHint: 'sharma-medical-store',
      addressHint: EXAMPLE_ADDRESS,
    };
  }

  return {
    name: cleanName,
    district: cleanDistrict,
    isExample: false,
    slugHint: slugFor(cleanName),
    addressHint: `${slugFor(cleanName)}-${CODE_PLACEHOLDER}`,
  };
}

/**
 * Build the /app/ signup URL carrying the typed shop name and district.
 */
export function signupHref(name, district) {
  const cleanName = cleanSpaces(name);
  if (!cleanName) {
    return '/app/';
  }
  const cleanDistrict = cleanSpaces(district);
  const params = new URLSearchParams();
  params.set('name', cleanName);
  if (cleanDistrict) {
    params.set('district', cleanDistrict);
  }
  return `/app/?${params.toString()}`;
}
