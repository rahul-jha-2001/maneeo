const BOOLEAN_PROPS = new Set([
  'disabled',
  'checked',
  'selected',
  'hidden',
  'required',
  'readOnly',
  'multiple',
  'open',
]);

/**
 * Create a DOM element safely. String and number children always become Text nodes;
 * HTML is never parsed.
 *
 * In Node tests without a global `document`, pass `{ document }` as `this`:
 *   el.call({ document: fakeDoc }, 'p', {}, 'hello')
 */
export function el(tag, props = null, ...children) {
  const doc = this?.document ?? globalThis.document;
  if (!doc) {
    throw new Error('No document available for el()');
  }
  const node = doc.createElement(tag);

  if (props && typeof props === 'object') {
    for (const [key, value] of Object.entries(props)) {
      if (value === undefined || value === null) continue;
      if (key === 'class' || key === 'className') {
        node.className = String(value);
      } else if (key === 'dataset' && typeof value === 'object') {
        for (const [dk, dv] of Object.entries(value)) {
          if (dv !== undefined && dv !== null) {
            node.dataset[dk] = String(dv);
          }
        }
      } else if (key.startsWith('on') && typeof value === 'function') {
        node.addEventListener(key.slice(2).toLowerCase(), value);
      } else if (BOOLEAN_PROPS.has(key)) {
        node[key] = Boolean(value);
        if (Boolean(value)) {
          node.setAttribute(key.toLowerCase(), '');
        }
      } else if (key === 'value' && 'value' in node) {
        node.value = String(value);
      } else {
        node.setAttribute(key, String(value));
      }
    }
  }

  const append = (child) => {
    if (child === null || child === undefined || child === false) return;
    if (Array.isArray(child)) {
      for (const item of child) append(item);
      return;
    }
    if (typeof child === 'string' || typeof child === 'number') {
      node.appendChild(doc.createTextNode(String(child)));
      return;
    }
    node.appendChild(child);
  };

  for (const child of children) {
    append(child);
  }
  return node;
}

/**
 * Wrap an async action tied to a button so rapid double-clicks only fire once.
 */
export function oncePending(button, asyncFn) {
  let pending = false;
  return async function wrapped(...args) {
    if (pending) {
      return undefined;
    }
    pending = true;
    const prevDisabled = Boolean(button?.disabled);
    if (button) {
      button.disabled = true;
      button.setAttribute('aria-busy', 'true');
    }
    try {
      return await asyncFn.apply(this, args);
    } finally {
      pending = false;
      if (button) {
        button.disabled = prevDisabled;
        button.removeAttribute('aria-busy');
      }
    }
  };
}

/**
 * A table cell for secondary detail (strength, form, maker). A missing value
 * shows "—" in the table and is marked .is-empty, so the phone layout, which
 * joins these cells into one line, can leave it out.
 */
export function metaCell(value) {
  const empty = value === null || value === undefined || String(value).trim() === '';
  return el.call(this, 'td', { class: empty ? 'cell-meta is-empty' : 'cell-meta' }, empty ? '—' : String(value));
}
