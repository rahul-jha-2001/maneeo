import { t } from './i18n.js';

const CODE_TO_KEY = {
  owner_only: 'errors.ownerOnly',
  premises_not_found: 'errors.premisesNotFound',
  payload_too_large: 'errors.fileTooLarge',
  file_too_large: 'errors.fileTooLarge',
  unsupported_media_type: 'errors.fileBadType',
  unsupported_file_type: 'errors.fileBadType',
  invalid_phone: 'errors.invalidPhone',
  slug_taken: 'errors.slugTaken',
  slug_locked: 'errors.slugLocked',
  invite_exists: 'errors.inviteExists',
  member_exists: 'errors.memberExists',
  cannot_remove_owner: 'errors.cannotRemoveOwner',
  medicine_exists: 'errors.medicineExists',
  barcode_exists: 'errors.barcodeExists',
  insufficient_stock: 'errors.insufficientStock',
  stock_out_of_date: 'errors.stockOutOfDate',
  stock_unknown: 'errors.stockUnknown',
  opening_exists: 'errors.openingExists',
  invalid_quantity: 'errors.invalidQuantity',
  invalid_spreadsheet: 'errors.invalidSpreadsheet',
  invalid_mapping: 'errors.invalidMapping',
  duplicate_import: 'errors.duplicateImport',
  import_has_errors: 'errors.importHasErrors',
  confirm_slug_mismatch: 'errors.confirmSlugMismatch',
  slug_mismatch: 'errors.confirmSlugMismatch',
  user_disabled: 'errors.userDisabled',
  authentication_required: 'errors.authRequired',
  service_unavailable: 'errors.serviceUnavailable',
};

export function errorMessage(err, lang) {
  if (!err || typeof err !== 'object') {
    return t('errors.generic', {}, lang);
  }
  const code = typeof err.code === 'string' ? err.code : '';
  if (code && CODE_TO_KEY[code]) {
    return t(CODE_TO_KEY[code], {}, lang);
  }
  const status = Number(err.status);
  if (status === 0) {
    return t('errors.noConnection', {}, lang);
  }
  if (status === 413) {
    return t('errors.fileTooLarge', {}, lang);
  }
  if (status === 415) {
    return t('errors.fileBadType', {}, lang);
  }
  if (status === 401) {
    return t('errors.authRequired', {}, lang);
  }
  if (status === 503) {
    return t('errors.serviceUnavailable', {}, lang);
  }
  return t('errors.generic', {}, lang);
}
