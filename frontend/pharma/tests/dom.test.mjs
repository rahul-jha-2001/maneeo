import test from 'node:test';
import assert from 'node:assert/strict';
import { el, metaCell, oncePending } from '../src/js/dom.js';

function createFakeDocument() {
  class FakeTextNode {
    constructor(text) {
      this.nodeType = 3;
      this.data = text;
    }
    get textContent() {
      return this.data;
    }
  }
  class FakeElement {
    constructor(tag) {
      this.nodeType = 1;
      this.tagName = tag.toUpperCase();
      this.attributes = new Map();
      this.children = [];
      this.childNodes = [];
      this.listeners = new Map();
      this.disabled = false;
      this.className = '';
      this.dataset = {};
    }
    setAttribute(name, value) {
      this.attributes.set(name, String(value));
    }
    getAttribute(name) {
      return this.attributes.has(name) ? this.attributes.get(name) : null;
    }
    removeAttribute(name) {
      this.attributes.delete(name);
    }
    addEventListener(type, fn) {
      this.listeners.set(type, fn);
    }
    appendChild(node) {
      this.childNodes.push(node);
      if (node.nodeType === 1) {
        this.children.push(node);
      }
      return node;
    }
    get textContent() {
      return this.childNodes.map((n) => n.textContent).join('');
    }
  }
  return {
    createElement: (tag) => new FakeElement(tag),
    createTextNode: (text) => new FakeTextNode(text),
  };
}

test('test_render_escapes_markup', () => {
  const doc = createFakeDocument();
  const payload = '<script>x</script> & Co';
  const node = el.call({ document: doc }, 'p', {}, payload);
  assert.equal(node.textContent, payload);
  assert.equal(node.children.length, 0);
});

test('oncePending sends once', async () => {
  const doc = createFakeDocument();
  const button = doc.createElement('button');
  let runs = 0;
  let release;
  const gate = new Promise((r) => {
    release = r;
  });

  const handler = oncePending(button, async () => {
    runs += 1;
    await gate;
    return 'ok';
  });

  const first = handler();
  assert.equal(button.disabled, true);
  assert.equal(button.getAttribute('aria-busy'), 'true');

  const second = handler();
  assert.equal(runs, 1);

  release();
  await Promise.all([first, second]);
  assert.equal(runs, 1);
  assert.equal(button.disabled, false);
  assert.equal(button.getAttribute('aria-busy'), null);
});

test('metaCell marks missing detail as empty but still shows a dash', () => {
  const ctx = { document: createFakeDocument() };
  const missing = metaCell.call(ctx, null);
  assert.equal(missing.textContent, '—');
  assert.match(missing.className, /is-empty/);
  const blank = metaCell.call(ctx, '  ');
  assert.match(blank.className, /is-empty/);
  const present = metaCell.call(ctx, '5mg');
  assert.equal(present.textContent, '5mg');
  assert.doesNotMatch(present.className, /is-empty/);
});
