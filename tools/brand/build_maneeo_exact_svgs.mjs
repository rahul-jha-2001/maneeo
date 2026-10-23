#!/usr/bin/env node

import fs from 'node:fs';
import path from 'node:path';

const traceDir = '/tmp/maneeo-trace';
const outputDir = 'docs/brand/maneeo/assets/exact';
const appOutputDir = 'unknown/assets/brand/maneeo/exact';
const readPath = (name) => fs.readFileSync(path.join(traceDir, `${name}.path`), 'utf8').trim();
const paths = {
  symbolGreen: readPath('symbol-green'),
  symbolOrange: readPath('symbol-orange'),
  lockupGreen: readPath('lockup-green'),
  lockupOrange: readPath('lockup-orange'),
  lockupWord: readPath('lockup-word'),
};

const metadata = `
  <title>Maneeo</title>
  <desc>Faithful vector trace of the approved Maneeo countermark.</desc>`;

const symbolGradient = `<defs><linearGradient id="maneeo-green" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#21653f"/><stop offset="0.38" stop-color="#286c45"/><stop offset="0.58" stop-color="#91bd98"/><stop offset="1" stop-color="#9bc8a1"/></linearGradient></defs>`;
const lockupGradient = `<defs><linearGradient id="maneeo-green" x1="0" y1="0" x2="1" y2="0"><stop offset="0" stop-color="#246741"/><stop offset="0.38" stop-color="#2a7048"/><stop offset="0.58" stop-color="#98cba5"/><stop offset="1" stop-color="#a1cfaa"/></linearGradient></defs>`;

const files = {
  'maneeo-mark-exact.svg': `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1774 887" role="img">${metadata}${symbolGradient}
  <path fill="url(#maneeo-green)" fill-rule="evenodd" d="${paths.symbolGreen}"/>
  <path fill="#df8b25" fill-rule="evenodd" d="${paths.symbolOrange}"/>
</svg>`,
  'maneeo-mark-monochrome-exact.svg': `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1774 887" role="img">${metadata}
  <g fill="#20231f" fill-rule="evenodd"><path d="${paths.symbolGreen}"/><path d="${paths.symbolOrange}"/></g>
</svg>`,
  'maneeo-wordmark-exact.svg': `<svg xmlns="http://www.w3.org/2000/svg" viewBox="790 270 1220 225" role="img">${metadata}
  <path fill="#1b1e1a" fill-rule="evenodd" d="${paths.lockupWord}"/>
</svg>`,
  'maneeo-lockup-exact.svg': `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 2172 724" role="img">${metadata}${lockupGradient}
  <path fill="url(#maneeo-green)" fill-rule="evenodd" d="${paths.lockupGreen}"/>
  <path fill="#e88d1b" fill-rule="evenodd" d="${paths.lockupOrange}"/>
  <path fill="#1b1e1a" fill-rule="evenodd" d="${paths.lockupWord}"/>
</svg>`,
};

for (const directory of [outputDir, appOutputDir]) {
  fs.mkdirSync(directory, { recursive: true });
  for (const [filename, source] of Object.entries(files)) {
    fs.writeFileSync(path.join(directory, filename), `${source}\n`);
  }
}

console.log(`wrote ${Object.keys(files).length} standalone SVGs to ${outputDir} and ${appOutputDir}`);
