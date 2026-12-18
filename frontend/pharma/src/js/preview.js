const EXAMPLE_NAME = 'Sharma Medical Store';
const EXAMPLE_DISTRICT = 'Lucknow';

function cleanSpaces(value) {
  return String(value ?? '')
    .trim()
    .replace(/\s+/g, ' ');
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
    };
  }

  const slugHint = cleanName
    .toLowerCase()
    .replace(/\s+/g, '-')
    .replace(/[^a-z0-9-]/g, '')
    .replace(/-+/g, '-')
    .replace(/^-|-$/g, '')
    .slice(0, 64);

  return {
    name: cleanName,
    district: cleanDistrict || EXAMPLE_DISTRICT,
    isExample: false,
    slugHint,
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
