#!/usr/bin/env node

// Converts a thresholded ASCII PGM mask into compact, even-odd SVG paths.
// The outline follows pixel-cell boundaries, so it preserves the source
// silhouette without inventing Bezier geometry or substituting a font.

import fs from 'node:fs';

const [, , inputPath, outputPath, epsilonArg = '1.25'] = process.argv;
if (!inputPath || !outputPath) {
  throw new Error('usage: trace_pgm_to_svg_path.mjs input.pgm output.txt [epsilon]');
}

const tokens = fs
  .readFileSync(inputPath, 'utf8')
  .replace(/#[^\n]*/g, '')
  .trim()
  .split(/\s+/);

if (tokens.shift() !== 'P2') throw new Error('only ASCII PGM (P2) is supported');
const width = Number(tokens.shift());
const height = Number(tokens.shift());
const max = Number(tokens.shift());
const pixels = Uint8Array.from(tokens.map((value) => Number(value) > max / 2));
const filled = (x, y) => x >= 0 && y >= 0 && x < width && y < height && pixels[y * width + x];
const key = (x, y) => `${x},${y}`;
const edges = new Map();

function addEdge(ax, ay, bx, by) {
  const start = key(ax, ay);
  const list = edges.get(start) ?? [];
  list.push([bx, by]);
  edges.set(start, list);
}

for (let y = 0; y < height; y += 1) {
  for (let x = 0; x < width; x += 1) {
    if (!filled(x, y)) continue;
    if (!filled(x, y - 1)) addEdge(x, y, x + 1, y);
    if (!filled(x + 1, y)) addEdge(x + 1, y, x + 1, y + 1);
    if (!filled(x, y + 1)) addEdge(x + 1, y + 1, x, y + 1);
    if (!filled(x - 1, y)) addEdge(x, y + 1, x, y);
  }
}

function takeEdge(x, y) {
  const start = key(x, y);
  const list = edges.get(start);
  if (!list?.length) return null;
  const next = list.pop();
  if (!list.length) edges.delete(start);
  return next;
}

const distanceToSegment = (point, start, end) => {
  const dx = end[0] - start[0];
  const dy = end[1] - start[1];
  if (dx === 0 && dy === 0) return Math.hypot(point[0] - start[0], point[1] - start[1]);
  const t = Math.max(0, Math.min(1, ((point[0] - start[0]) * dx + (point[1] - start[1]) * dy) / (dx * dx + dy * dy)));
  return Math.hypot(point[0] - (start[0] + t * dx), point[1] - (start[1] + t * dy));
};

function simplify(points, epsilon) {
  if (points.length < 4) return points;
  let greatest = 0;
  let index = 0;
  for (let i = 1; i < points.length - 1; i += 1) {
    const distance = distanceToSegment(points[i], points[0], points.at(-1));
    if (distance > greatest) {
      greatest = distance;
      index = i;
    }
  }
  if (greatest <= epsilon) return [points[0], points.at(-1)];
  return [
    ...simplify(points.slice(0, index + 1), epsilon).slice(0, -1),
    ...simplify(points.slice(index), epsilon),
  ];
}

const loops = [];
while (edges.size) {
  const firstKey = edges.keys().next().value;
  const start = firstKey.split(',').map(Number);
  const loop = [start];
  let current = start;
  while (true) {
    const next = takeEdge(current[0], current[1]);
    if (!next) break;
    if (next[0] === start[0] && next[1] === start[1]) break;
    loop.push(next);
    current = next;
  }
  if (loop.length > 8) {
    // Rotate the closed loop before RDP so the artificial seam is not placed
    // at an arbitrary high-curvature point.
    const pivot = loop.reduce((best, point, i) => (point[0] < loop[best][0] ? i : best), 0);
    const rotated = [...loop.slice(pivot), ...loop.slice(0, pivot), loop[pivot]];
    loops.push(simplify(rotated, Number(epsilonArg)));
  }
}

const path = loops
  .map((loop) => `M${loop.map(([x, y]) => `${x} ${y}`).join('L')}Z`)
  .join('');

fs.writeFileSync(outputPath, `${path}\n`);
console.log(JSON.stringify({ width, height, loops: loops.length, pathBytes: path.length }));
