import qrcode from '../vendor/qrcode-2.0.4.js';

function makeQrMatrix(text, ecc = 'M') {
  const qr = qrcode(0, ecc);
  qr.addData(String(text || ''));
  qr.make();
  return qr;
}

/**
 * Generate deterministic, crisp SVG markup for a QR code.
 * Output is pure library geometry (never user HTML), safe for a dedicated SVG container.
 */
export function qrSvg(text, { margin = 4, ecc = 'M' } = {}) {
  const qr = makeQrMatrix(text, ecc);
  const count = qr.getModuleCount();
  const total = count + margin * 2;
  const cmds = [];
  for (let r = 0; r < count; r += 1) {
    for (let c = 0; c < count; c += 1) {
      if (qr.isDark(r, c)) {
        cmds.push(`M${c + margin} ${r + margin}h1v1h-1z`);
      }
    }
  }
  return (
    `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${total} ${total}" ` +
    `role="img" aria-label="QR code" shape-rendering="crispEdges">` +
    `<rect width="${total}" height="${total}" fill="#FFFFFF"/>` +
    `<path d="${cmds.join('')}" fill="#000000"/>` +
    `</svg>`
  );
}

/**
 * Render a QR code to a PNG Blob via HTMLCanvasElement (for bill printing / downloads).
 */
export async function qrPngBlob(text, sizePx = 1024, { margin = 4, ecc = 'M' } = {}) {
  const qr = makeQrMatrix(text, ecc);
  const count = qr.getModuleCount();
  const totalModules = count + margin * 2;
  const cell = Math.max(1, Math.floor(sizePx / totalModules));
  const drawn = cell * totalModules;
  const offset = Math.floor((sizePx - drawn) / 2);

  const canvas = document.createElement('canvas');
  canvas.width = sizePx;
  canvas.height = sizePx;
  const ctx = canvas.getContext('2d');
  ctx.fillStyle = '#FFFFFF';
  ctx.fillRect(0, 0, sizePx, sizePx);
  ctx.fillStyle = '#000000';
  for (let r = 0; r < count; r += 1) {
    for (let c = 0; c < count; c += 1) {
      if (qr.isDark(r, c)) {
        ctx.fillRect(offset + (c + margin) * cell, offset + (r + margin) * cell, cell, cell);
      }
    }
  }
  return new Promise((resolve, reject) => {
    canvas.toBlob((blob) => {
      if (blob) resolve(blob);
      else reject(new Error('Could not encode QR PNG'));
    }, 'image/png');
  });
}
