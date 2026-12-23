// The example stock file shown on the import screen and offered as a
// download. Header names are ones the server's column matcher recognises
// (pharma/backend/src/imports/mapping.py); values use the formats it parses.

// Required columns first (name, quantity), then prices, then the optional
// details, so a phone shows what matters before the table scrolls sideways.
const BASE_HEADERS = ['Item Name', 'Qty', 'MRP', 'Expiry', 'Batch', 'Generic', 'Strength', 'Company', 'Pack'];

const BASE_ROWS = [
  ['Dolo 650', '40', '33.60', '03/2027', 'DL2411', 'Paracetamol', '650mg', 'Micro Labs', '15 tabs'],
  ['Pan 40', '30', '159.00', 'Sep-27', 'PN0925', 'Pantoprazole', '40mg', 'Alkem', '15 tabs'],
  ['ORS Electral', '60', '22.00', '11/2026', 'EL1102', 'Oral Rehydration Salts', '', 'FDC', '21.8 g'],
];

// PTR and PTC for the same three rows, in order; shown right after MRP.
const HOSPITAL_PRICES = [
  ['25.60', '30.20'],
  ['118.40', '143.10'],
  ['16.50', '19.80'],
];

export function sampleTable(pharmacyType) {
  if (pharmacyType !== 'hospital') {
    return { headers: [...BASE_HEADERS], rows: BASE_ROWS.map((r) => [...r]) };
  }
  const afterMrp = BASE_HEADERS.indexOf('MRP') + 1;
  const insert = (list, extra) => [...list.slice(0, afterMrp), ...extra, ...list.slice(afterMrp)];
  return {
    headers: insert(BASE_HEADERS, ['PTR', 'PTC']),
    rows: BASE_ROWS.map((r, i) => insert(r, HOSPITAL_PRICES[i])),
  };
}

export function sampleCsv(pharmacyType) {
  const { headers, rows } = sampleTable(pharmacyType);
  return [headers, ...rows].map((r) => r.join(',')).join('\n') + '\n';
}
