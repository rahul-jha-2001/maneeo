/**
 * Map backend GET /api/premises/{id}/readiness onto the four-item checklist:
 * licence, pharmacist, stock, qr.
 *
 * Backend shape (pharma/backend/src/publishing/router.py):
 *   { rule_id, findings: [{ code, blocking, message, details }], can_publish, last_publish_error }
 */
export function toChecklist(readiness, options = {}) {
  const findings = Array.isArray(readiness?.findings) ? readiness.findings : [];
  const byCode = new Map(findings.map((f) => [f.code, f]));

  const isPublished = Boolean(
    options.isPublished ?? readiness?.is_published ?? readiness?.has_publication ?? false
  );

  const licenceMissing = byCode.get('licence_present');
  const licenceExpiring = byCode.get('licence_expiring');

  const pharmacistMissing = byCode.get('pharmacist_present');
  const pharmacistPhoto = byCode.get('pharmacist_photo');

  const stockMissing = byCode.get('has_stock_items');
  const pricesMissing = byCode.get('medicine_prices');
  const stockStale = byCode.get('stock_fresh');
  const unknownStock = byCode.get('unknown_stock_items');

  const stockDetail =
    stockMissing?.message ||
    pricesMissing?.message ||
    stockStale?.message ||
    unknownStock?.message ||
    null;

  return [
    {
      key: 'licence',
      done: !licenceMissing,
      detail: licenceMissing?.message || licenceExpiring?.message || null,
      href: '/app/licences',
    },
    {
      key: 'pharmacist',
      done: !pharmacistMissing && !pharmacistPhoto,
      detail: pharmacistMissing?.message || pharmacistPhoto?.message || null,
      href: '/app/pharmacists',
    },
    {
      key: 'stock',
      done: !stockMissing && !pricesMissing,
      detail: stockDetail,
      href: '/app/stock',
    },
    {
      key: 'qr',
      done: isPublished,
      detail: null,
      href: isPublished ? '/app/sign' : '/app/publish',
    },
  ];
}

export function readyCount(list) {
  if (!Array.isArray(list)) {
    return 0;
  }
  return list.filter((item) => Boolean(item?.done)).length;
}
