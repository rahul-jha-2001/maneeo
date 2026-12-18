export const MAX_UPLOAD_BYTES = 5 * 1024 * 1024;

export const DOC_TYPES = ['image/jpeg', 'image/png', 'application/pdf'];
export const PHOTO_TYPES = ['image/jpeg', 'image/png', 'image/webp'];
export const SPREADSHEET_TYPES = [
  'text/csv',
  'application/csv',
  'text/plain',
  'application/vnd.ms-excel',
  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
];

/**
 * Validate a browser File-like object before uploading.
 * Returns null if valid, or 'too_large' | 'bad_type'.
 */
export function checkFile(file, { maxBytes = MAX_UPLOAD_BYTES, types = DOC_TYPES, extensions = null } = {}) {
  if (!file || typeof file.size !== 'number') {
    return 'bad_type';
  }
  if (file.size <= 0) {
    return 'bad_type';
  }
  if (file.size > maxBytes) {
    return 'too_large';
  }
  const mime = String(file.type || '').toLowerCase().trim();
  const allowed = Array.isArray(types) ? types.map((s) => s.toLowerCase()) : [];
  if (mime && allowed.includes(mime)) {
    return null;
  }
  if (Array.isArray(extensions) && typeof file.name === 'string') {
    const lowerName = file.name.toLowerCase();
    if (extensions.some((ext) => lowerName.endsWith(ext.toLowerCase()))) {
      return null;
    }
  }
  return 'bad_type';
}

/**
 * Upload a file to POST /api/premises/{id}/files.
 */
export async function uploadPremisesFile(api, premisesId, purpose, file) {
  const form = new FormData();
  form.append('purpose', purpose);
  form.append('file', file);
  return api.upload(`/api/premises/${premisesId}/files`, form);
}

/**
 * Fetch an authenticated private image file via api.blob and display it in an <img>.
 */
export async function loadPrivateImage(api, path, imgEl) {
  try {
    const blob = await api.blob(path);
    const url = URL.createObjectURL(blob);
    imgEl.src = url;
    imgEl.addEventListener(
      'load',
      () => {
        setTimeout(() => URL.revokeObjectURL(url), 10000);
      },
      { once: true }
    );
  } catch {
    // Keep broken/fallback state quietly
  }
}
