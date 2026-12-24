import { el, oncePending } from '../../dom.js';
import { dateInputAttrs, dateValue, limitToTypedDate } from '../dateInput.js';
import { errorMessage } from '../../errors.js';
import { formatDate, formatPaise, formatQty } from '../../format.js';
import { getLang, t } from '../../i18n.js';
import { paiseToInputStr, parseRupeesToPaise } from '../importflow.js';

function optStr(v) {
  const s = String(v || '').trim();
  return s || null;
}

export async function render(root, ctx) {
  const lang = getLang();
  const { api, premises, params } = ctx;
  const medId = params?.medicineId;
  const isHospital = premises.pharmacy_type === 'hospital';

  root.textContent = '';
  const screen = el('section', { class: 'app-screen' });
  screen.appendChild(el('p', { class: 'screen-sub' }, t('common.loading', {}, lang)));
  root.appendChild(screen);

  let notice = null;
  let editOpen = false;
  let activeKind = null;

  async function refresh() {
    const [med, mvResp] = await Promise.all([
      api.get(`/api/premises/${premises.id}/medicines/${medId}`),
      api.get(`/api/premises/${premises.id}/stock-movements?medicine_id=${encodeURIComponent(medId)}&limit=100`),
    ]);
    document.title = `${med.brand_name} — ${t('brand.name', {}, lang)}`;
    draw(med, Array.isArray(mvResp?.items) ? mvResp.items : []);
  }

  function draw(med, movements) {
    screen.textContent = '';

    const subParts = [med.generic_name, med.strength, med.dosage_form, med.manufacturer, med.pack_size].filter(Boolean);
    screen.appendChild(
      el(
        'div',
        { class: 'screen-head screen-head--row' },
        el(
          'div',
          {},
          el('a', { class: 'btn btn-ghost btn-sm', href: '/app/stock', 'data-link': '' }, `← ${t('nav.stock', {}, lang)}`),
          el('h1', { class: 'shop-title-wrap' }, med.brand_name),
          subParts.length ? el('p', { class: 'screen-sub' }, subParts.join(' · ')) : null
        ),
        el(
          'div',
          { class: 'screen-head__actions' },
          el(
            'span',
            { class: `status-chip ${med.on_hand === null ? 'status-chip--missing' : 'status-chip--ready'} tabular` },
            `${t('public.colQty', {}, lang)}: ${formatQty(med.on_hand)}`
          ),
          el(
            'button',
            {
              type: 'button',
              class: 'btn btn-secondary btn-sm',
              onClick: () => {
                editOpen = !editOpen;
                draw(med, movements);
              },
            },
            t('common.edit', {}, lang)
          )
        )
      )
    );

    if (notice) {
      screen.appendChild(
        el(
          'div',
          {
            class: `banner ${notice.kind === 'error' ? 'banner--error' : 'banner--ok'}`,
            role: notice.kind === 'error' ? 'alert' : 'status',
          },
          notice.text
        )
      );
    }

    // Price summary strip
    const priceBits = [];
    if (med.mrp_paise !== null) priceBits.push(`MRP: ${formatPaise(med.mrp_paise)}`);
    if (med.sale_price_paise !== null) priceBits.push(`Sale: ${formatPaise(med.sale_price_paise)}`);
    if (isHospital || med.ptr_paise !== null) priceBits.push(`PTR: ${formatPaise(med.ptr_paise)}`);
    if (isHospital || med.ptc_paise !== null) priceBits.push(`PTC: ${formatPaise(med.ptc_paise)}`);
    if (priceBits.length) {
      screen.appendChild(el('div', { class: 'card tabular' }, el('p', {}, priceBits.join('  ·  '))));
    }

    if (editOpen) {
      screen.appendChild(buildEditForm(med, movements));
    }

    // Movement buttons + active movement form
    const movementCard = el('section', { class: 'card app-form' });
    const kindButtons = el('div', { class: 'form-actions' });
    const kinds =
      med.on_hand === null
        ? [
            { id: 'opening', label: t('stock.recordOpening', {}, lang) },
            { id: 'count', label: t('stock.recordCount', {}, lang) },
          ]
        : [
            { id: 'receipt', label: t('stock.recordReceipt', {}, lang) },
            { id: 'issue', label: t('stock.recordIssue', {}, lang) },
            { id: 'count', label: t('stock.recordCount', {}, lang) },
          ];

    if (!activeKind || !kinds.some((k) => k.id === activeKind)) {
      activeKind = kinds[0].id;
    }

    for (const k of kinds) {
      kindButtons.appendChild(
        el(
          'button',
          {
            type: 'button',
            class: `btn btn-sm ${activeKind === k.id ? 'btn-primary' : 'btn-secondary'}`,
            'aria-pressed': activeKind === k.id ? 'true' : 'false',
            onClick: () => {
              activeKind = k.id;
              draw(med, movements);
            },
          },
          k.label
        )
      );
    }

    movementCard.appendChild(kindButtons);
    movementCard.appendChild(buildMovementForm(med, activeKind));
    screen.appendChild(movementCard);

    // Movements history (newest first from API)
    const histSection = el(
      'section',
      { class: 'app-screen' },
      el('h2', {}, t('stock.movementsTitle', {}, lang))
    );
    if (movements.length === 0) {
      histSection.appendChild(el('div', { class: 'card' }, el('p', { class: 'screen-sub' }, t('stock.noMovements', {}, lang))));
    } else {
      const tbody = el('tbody');
      for (const mv of movements) {
        const deltaStr = mv.delta > 0 ? `+${mv.delta}` : String(mv.delta);
        tbody.appendChild(
          el(
            'tr',
            {},
            el('td', {}, formatDate(mv.occurred_at, lang)),
            el('td', {}, mv.kind),
            el('td', { class: 'num' }, deltaStr),
            el('td', { class: 'num' }, formatQty(mv.resulting_on_hand)),
            el('td', {}, mv.batch_no || '—'),
            el('td', {}, mv.expiry_date ? formatDate(mv.expiry_date, lang) : '—'),
            el('td', {}, mv.reason || '—')
          )
        );
      }
      histSection.appendChild(
        el(
          'div',
          { class: 'app-table-wrap' },
          el(
            'table',
            { class: 'app-table' },
            el(
              'thead',
              {},
              el(
                'tr',
                {},
                el('th', { scope: 'col' }, 'Date'),
                el('th', { scope: 'col' }, 'Type'),
                el('th', { scope: 'col', class: 'num' }, 'Change'),
                el('th', { scope: 'col', class: 'num' }, 'On hand'),
                el('th', { scope: 'col' }, 'Batch'),
                el('th', { scope: 'col' }, 'Expiry'),
                el('th', { scope: 'col' }, 'Note')
              )
            ),
            tbody
          )
        )
      );
    }
    screen.appendChild(histSection);
  }

  function buildMovementForm(med, kind) {
    const errBox = el('div', { class: 'banner banner--error', role: 'alert', hidden: true });
    const qtyInput = el('input', {
      id: 'mv-qty',
      type: 'number',
      inputmode: 'numeric',
      min: kind === 'receipt' || kind === 'issue' ? '1' : '0',
      step: '1',
      class: 'input tabular',
      required: true,
    });
    const batchInput = el('input', { id: 'mv-batch', type: 'text', class: 'input', maxlength: '128' });
    const expiryInput = el('input', dateInputAttrs('mv-expiry', null));
    limitToTypedDate(expiryInput);
    const reasonInput = el('input', { id: 'mv-reason', type: 'text', class: 'input', maxlength: '500' });

    const labelMap = {
      opening: t('stock.recordOpening', {}, lang),
      receipt: t('stock.recordReceipt', {}, lang),
      issue: t('stock.recordIssue', {}, lang),
      count: t('stock.recordCount', {}, lang),
    };
    const submitBtn = el('button', { type: 'submit', class: 'btn btn-primary' }, labelMap[kind] || t('common.save', {}, lang));

    const form = el(
      'form',
      { class: 'app-form', novalidate: '' },
      errBox,
      el(
        'div',
        { class: 'form-row-3' },
        el('div', { class: 'field' }, el('label', { for: 'mv-qty' }, t('stock.qtyLabel', {}, lang)), qtyInput),
        el('div', { class: 'field' }, el('label', { for: 'mv-batch' }, t('stock.batchLabel', {}, lang)), batchInput),
        el('div', { class: 'field' }, el('label', { for: 'mv-expiry' }, t('stock.expiryLabel', {}, lang)), expiryInput)
      ),
      el('div', { class: 'field' }, el('label', { for: 'mv-reason' }, t('stock.noteLabel', {}, lang)), reasonInput),
      el('div', { class: 'form-actions' }, submitBtn)
    );

    const doSubmit = oncePending(submitBtn, async () => {
      errBox.hidden = true;
      const raw = qtyInput.value.trim();
      if (!/^\d+$/.test(raw)) {
        errBox.textContent = t('errors.invalidQuantity', {}, lang);
        errBox.hidden = false;
        qtyInput.focus();
        return;
      }
      const expiry = dateValue(expiryInput.value);
      if (!expiry.ok) {
        errBox.textContent = t('errors.invalidDate', {}, lang);
        errBox.hidden = false;
        expiryInput.focus();
        return;
      }
      const quantity = Number.parseInt(raw, 10);
      try {
        await api.post(`/api/premises/${premises.id}/stock-movements`, {
          medicine_id: med.id,
          kind,
          quantity,
          batch_no: optStr(batchInput.value),
          expiry_date: expiry.value,
          reason: optStr(reasonInput.value),
        });
        notice = { kind: 'ok', text: t('stock.movementSaved', {}, lang) };
        await refresh();
      } catch (err) {
        errBox.textContent = errorMessage(err, lang);
        errBox.hidden = false;
      }
    });

    form.addEventListener('submit', (e) => {
      e.preventDefault();
      doSubmit();
    });
    return form;
  }

  function buildEditForm(med, movements) {
    const errBox = el('div', { class: 'banner banner--error', role: 'alert', hidden: true });
    const brandInput = el('input', { id: 'edit-brand', type: 'text', class: 'input', value: med.brand_name || '', required: true });
    const genericInput = el('input', { id: 'edit-generic', type: 'text', class: 'input', value: med.generic_name || '' });
    const strengthInput = el('input', { id: 'edit-strength', type: 'text', class: 'input', value: med.strength || '' });
    const formInput = el('input', { id: 'edit-form', type: 'text', class: 'input', value: med.dosage_form || '' });
    const makerInput = el('input', { id: 'edit-maker', type: 'text', class: 'input', value: med.manufacturer || '' });
    const packInput = el('input', { id: 'edit-pack', type: 'text', class: 'input', value: med.pack_size || '' });
    const unitInput = el('input', { id: 'edit-unit', type: 'text', class: 'input', value: med.unit || '' });
    const mrpInput = el('input', { id: 'edit-mrp', type: 'text', inputmode: 'decimal', class: 'input tabular', value: paiseToInputStr(med.mrp_paise) });
    const ptrInput = el('input', { id: 'edit-ptr', type: 'text', inputmode: 'decimal', class: 'input tabular', value: paiseToInputStr(med.ptr_paise) });
    const ptcInput = el('input', { id: 'edit-ptc', type: 'text', inputmode: 'decimal', class: 'input tabular', value: paiseToInputStr(med.ptc_paise) });

    const saveBtn = el('button', { type: 'submit', class: 'btn btn-primary' }, t('common.save', {}, lang));
    const cancelBtn = el(
      'button',
      {
        type: 'button',
        class: 'btn btn-ghost',
        onClick: () => {
          editOpen = false;
          draw(med, movements);
        },
      },
      t('common.cancel', {}, lang)
    );

    const form = el(
      'form',
      { class: 'card app-form', novalidate: '' },
      el('h2', {}, t('common.edit', {}, lang)),
      errBox,
      el(
        'div',
        { class: 'form-row' },
        el('div', { class: 'field' }, el('label', { for: 'edit-brand' }, t('stock.brandLabel', {}, lang)), brandInput),
        el('div', { class: 'field' }, el('label', { for: 'edit-generic' }, t('stock.genericLabel', {}, lang)), genericInput)
      ),
      el(
        'div',
        { class: 'form-row-3' },
        el('div', { class: 'field' }, el('label', { for: 'edit-strength' }, t('stock.strengthLabel', {}, lang)), strengthInput),
        el('div', { class: 'field' }, el('label', { for: 'edit-form' }, t('stock.formLabel', {}, lang)), formInput),
        el('div', { class: 'field' }, el('label', { for: 'edit-maker' }, t('stock.makerLabel', {}, lang)), makerInput)
      ),
      el(
        'div',
        { class: 'form-row' },
        el('div', { class: 'field' }, el('label', { for: 'edit-pack' }, t('stock.packLabel', {}, lang)), packInput),
        el('div', { class: 'field' }, el('label', { for: 'edit-unit' }, t('stock.unitLabel', {}, lang)), unitInput)
      ),
      el(
        'div',
        { class: 'form-row-3' },
        el('div', { class: 'field' }, el('label', { for: 'edit-mrp' }, t('stock.mrpLabel', {}, lang)), mrpInput),
        el('div', { class: 'field' }, el('label', { for: 'edit-ptr' }, t('stock.ptrLabel', {}, lang)), ptrInput),
        el('div', { class: 'field' }, el('label', { for: 'edit-ptc' }, t('stock.ptcLabel', {}, lang)), ptcInput)
      ),
      el('div', { class: 'form-actions' }, saveBtn, cancelBtn)
    );

    const doSave = oncePending(saveBtn, async () => {
      errBox.hidden = true;
      const brand = brandInput.value.trim();
      if (!brand) {
        errBox.textContent = `${t('stock.brandLabel', {}, lang)} is required.`;
        errBox.hidden = false;
        return;
      }
      const mrp = parseRupeesToPaise(mrpInput.value);
      const ptr = parseRupeesToPaise(ptrInput.value);
      const ptc = parseRupeesToPaise(ptcInput.value);
      if (Number.isNaN(mrp) || Number.isNaN(ptr) || Number.isNaN(ptc)) {
        errBox.textContent = 'Enter valid rupee amounts (e.g. 45.50).';
        errBox.hidden = false;
        return;
      }
      try {
        await api.patch(`/api/premises/${premises.id}/medicines/${med.id}`, {
          brand_name: brand,
          generic_name: optStr(genericInput.value),
          strength: optStr(strengthInput.value),
          dosage_form: optStr(formInput.value),
          manufacturer: optStr(makerInput.value),
          pack_size: optStr(packInput.value),
          unit: optStr(unitInput.value),
          mrp_paise: mrp,
          ptr_paise: ptr,
          ptc_paise: ptc,
        });
        editOpen = false;
        notice = { kind: 'ok', text: t('stock.medicineSaved', {}, lang) };
        await refresh();
      } catch (err) {
        errBox.textContent = errorMessage(err, lang);
        errBox.hidden = false;
      }
    });

    form.addEventListener('submit', (e) => {
      e.preventDefault();
      doSave();
    });
    return form;
  }

  await refresh();
}
