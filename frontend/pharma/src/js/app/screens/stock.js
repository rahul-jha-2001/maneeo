import { confirmLocked, lockedConfirmButton } from '../stockConfirm.js';
import { el, metaCell, oncePending } from '../../dom.js';
import { errorMessage } from '../../errors.js';
import { daysSince, formatPaise, formatQty, isStale } from '../../format.js';
import { getLang, t } from '../../i18n.js';
import { debounce, latestOnly, MEDICINE_PAGE_SIZE } from '../../search.js';
import { parseRupeesToPaise } from '../importflow.js';

function verifiedLabel(iso, lang) {
  if (!iso) return t('home.neverVerified', {}, lang);
  const d = daysSince(iso);
  if (d === 0) return t('home.verifiedToday', {}, lang);
  return t('home.verifiedAgo', { days: d }, lang);
}

function optStr(v) {
  const s = String(v || '').trim();
  return s || null;
}

export async function render(root, ctx) {
  const lang = getLang();
  const { api, premises, refreshPremises } = ctx;
  const isHospital = premises.pharmacy_type === 'hospital';
  document.title = `${t('stock.title', {}, lang)} — ${t('brand.name', {}, lang)}`;

  root.textContent = '';
  const screen = el('section', { class: 'app-screen' });
  root.appendChild(screen);

  let currentQuery = '';
  let offset = 0;
  let total = 0;
  let allLoaded = [];
  let addFormOpen = false;
  let notice = null;

  const statusSlot = el('div', { 'aria-live': 'polite' });
  const headerSlot = el('div');
  const formSlot = el('div');
  const searchInput = el('input', {
    id: 'stock-search-input',
    type: 'search',
    class: 'input',
    placeholder: t('public.searchPlaceholder', {}, lang),
    autocomplete: 'off',
  });
  const countLine = el('p', { class: 'screen-sub', 'aria-live': 'polite' });
  const listSlot = el('div');

  const showMoreBtn = el(
    'button',
    { type: 'button', class: 'btn btn-secondary', hidden: true },
    t('common.showMore', {}, lang)
  );

  function renderNotice() {
    statusSlot.textContent = '';
    if (!notice) return;
    statusSlot.appendChild(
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

  function renderHeader(currentPremises) {
    headerSlot.textContent = '';
    const stale = isStale(currentPremises.stock_verified_at);
    const verifiedText = verifiedLabel(currentPremises.stock_verified_at, lang);

    const confirmBtn = el(
      'button',
      { type: 'button', class: 'btn btn-secondary btn-sm' },
      t('home.confirmStock', {}, lang)
    );
    confirmBtn.addEventListener(
      'click',
      oncePending(confirmBtn, async () => {
        notice = null;
        renderNotice();
        try {
          await api.post(`/api/premises/${currentPremises.id}/stock/confirm`, {});
          const fresh = (await refreshPremises()) || currentPremises;
          notice = { kind: 'ok', text: t('home.stockConfirmed', {}, lang) };
          renderNotice();
          renderHeader(fresh);
        } catch (err) {
          notice = { kind: 'error', text: errorMessage(err, lang) };
          renderNotice();
        }
      })
    );

    const addToggleBtn = el(
      'button',
      {
        type: 'button',
        class: 'btn btn-secondary btn-sm',
        onClick: () => {
          addFormOpen = !addFormOpen;
          renderAddForm();
        },
      },
      t('stock.addMedicine', {}, lang)
    );

    const meta = el(
      'div',
      { class: 'screen-head__actions' },
      el('span', { class: 'screen-sub tabular' }, t('stock.count', { count: total }, lang)),
      el('span', { class: `status-chip ${stale ? 'status-chip--stale' : 'status-chip--ready'}` }, verifiedText)
    );

    headerSlot.appendChild(
      el(
        'div',
        { class: 'screen-head screen-head--row' },
        el('div', {}, el('h1', {}, t('stock.title', {}, lang)), meta),
        el(
          'div',
          { class: 'screen-head__actions' },
          el('a', { class: 'btn btn-primary btn-sm', href: '/app/import', 'data-link': '' }, t('home.uploadStock', {}, lang)),
          confirmLocked(currentPremises.stock_verified_at) ? lockedConfirmButton(lang) : confirmBtn,
          addToggleBtn
        )
      )
    );
  }

  function renderAddForm() {
    formSlot.textContent = '';
    if (!addFormOpen) return;

    const formErr = el('div', { class: 'banner banner--error', role: 'alert', hidden: true });
    const showErr = (m) => {
      formErr.textContent = m;
      formErr.hidden = false;
    };

    const brandInput = el('input', { id: 'med-brand', type: 'text', class: 'input', maxlength: '255', required: true });
    const genericInput = el('input', { id: 'med-generic', type: 'text', class: 'input', maxlength: '255' });
    const strengthInput = el('input', { id: 'med-strength', type: 'text', class: 'input', maxlength: '128' });
    const formInput = el('input', { id: 'med-form', type: 'text', class: 'input', maxlength: '128' });
    const makerInput = el('input', { id: 'med-maker', type: 'text', class: 'input', maxlength: '255' });
    const packInput = el('input', { id: 'med-pack', type: 'text', class: 'input', maxlength: '128' });
    const unitInput = el('input', { id: 'med-unit', type: 'text', class: 'input', maxlength: '64', value: 'strip' });
    const barcodeInput = el('input', { id: 'med-barcode', type: 'text', class: 'input', maxlength: '128' });
    const mrpInput = el('input', { id: 'med-mrp', type: 'text', inputmode: 'decimal', class: 'input tabular' });
    const ptrInput = el('input', { id: 'med-ptr', type: 'text', inputmode: 'decimal', class: 'input tabular' });
    const ptcInput = el('input', { id: 'med-ptc', type: 'text', inputmode: 'decimal', class: 'input tabular' });
    const openingInput = el('input', { id: 'med-opening', type: 'number', inputmode: 'numeric', min: '0', step: '1', class: 'input tabular' });

    const saveBtn = el('button', { type: 'submit', class: 'btn btn-primary' }, t('common.save', {}, lang));
    const cancelBtn = el(
      'button',
      {
        type: 'button',
        class: 'btn btn-ghost',
        onClick: () => {
          addFormOpen = false;
          renderAddForm();
        },
      },
      t('common.cancel', {}, lang)
    );

    const form = el(
      'form',
      { class: 'card app-form', novalidate: '' },
      el('h2', {}, t('stock.addMedicine', {}, lang)),
      formErr,
      el(
        'div',
        { class: 'form-row' },
        el('div', { class: 'field' }, el('label', { for: 'med-brand' }, t('stock.brandLabel', {}, lang)), brandInput),
        el('div', { class: 'field' }, el('label', { for: 'med-generic' }, t('stock.genericLabel', {}, lang)), genericInput)
      ),
      el(
        'div',
        { class: 'form-row-3' },
        el('div', { class: 'field' }, el('label', { for: 'med-strength' }, t('stock.strengthLabel', {}, lang)), strengthInput),
        el('div', { class: 'field' }, el('label', { for: 'med-form' }, t('stock.formLabel', {}, lang)), formInput),
        el('div', { class: 'field' }, el('label', { for: 'med-maker' }, t('stock.makerLabel', {}, lang)), makerInput)
      ),
      el(
        'div',
        { class: 'form-row-3' },
        el('div', { class: 'field' }, el('label', { for: 'med-pack' }, t('stock.packLabel', {}, lang)), packInput),
        el('div', { class: 'field' }, el('label', { for: 'med-unit' }, t('stock.unitLabel', {}, lang)), unitInput),
        el('div', { class: 'field' }, el('label', { for: 'med-barcode' }, t('stock.barcodeLabel', {}, lang)), barcodeInput)
      ),
      el(
        'div',
        { class: isHospital ? 'form-row-3' : 'form-row' },
        el('div', { class: 'field' }, el('label', { for: 'med-mrp' }, t('stock.mrpLabel', {}, lang)), mrpInput),
        isHospital ? el('div', { class: 'field' }, el('label', { for: 'med-ptr' }, t('stock.ptrLabel', {}, lang)), ptrInput) : null,
        isHospital ? el('div', { class: 'field' }, el('label', { for: 'med-ptc' }, t('stock.ptcLabel', {}, lang)), ptcInput) : null,
        el('div', { class: 'field' }, el('label', { for: 'med-opening' }, t('stock.openingQtyLabel', {}, lang)), openingInput)
      ),
      el('div', { class: 'form-actions' }, saveBtn, cancelBtn)
    );

    const doSave = oncePending(saveBtn, async () => {
      formErr.hidden = true;
      const brand = brandInput.value.trim();
      if (!brand) {
        showErr(`${t('stock.brandLabel', {}, lang)} is required.`);
        brandInput.focus();
        return;
      }
      const mrpPaise = parseRupeesToPaise(mrpInput.value);
      const ptrPaise = isHospital ? parseRupeesToPaise(ptrInput.value) : null;
      const ptcPaise = isHospital ? parseRupeesToPaise(ptcInput.value) : null;
      if (Number.isNaN(mrpPaise) || Number.isNaN(ptrPaise) || Number.isNaN(ptcPaise)) {
        showErr('Enter valid rupee amounts (e.g. 45.50).');
        return;
      }
      const openRaw = openingInput.value.trim();
      let openingQty = null;
      if (openRaw !== '') {
        if (!/^\d+$/.test(openRaw)) {
          showErr(t('errors.invalidQuantity', {}, lang));
          return;
        }
        openingQty = Number.parseInt(openRaw, 10);
      }

      try {
        const created = await api.post(`/api/premises/${premises.id}/medicines`, {
          brand_name: brand,
          generic_name: optStr(genericInput.value),
          strength: optStr(strengthInput.value),
          dosage_form: optStr(formInput.value),
          manufacturer: optStr(makerInput.value),
          pack_size: optStr(packInput.value),
          unit: optStr(unitInput.value),
          barcode: optStr(barcodeInput.value),
          mrp_paise: mrpPaise,
          ptr_paise: ptrPaise,
          ptc_paise: ptcPaise,
        });
        if (openingQty !== null) {
          await api.post(`/api/premises/${premises.id}/stock-movements`, {
            medicine_id: created.id,
            kind: 'opening',
            quantity: openingQty,
          });
        }
        addFormOpen = false;
        notice = { kind: 'ok', text: t('stock.medicineSaved', {}, lang) };
        renderNotice();
        renderAddForm();
        await loadPage(true);
      } catch (err) {
        showErr(errorMessage(err, lang));
      }
    });

    form.addEventListener('submit', (e) => {
      e.preventDefault();
      doSave();
    });

    formSlot.appendChild(form);
  }

  function renderTable() {
    listSlot.textContent = '';
    if (allLoaded.length === 0) {
      countLine.textContent = '';
      showMoreBtn.hidden = true;
      listSlot.appendChild(
        el(
          'div',
          { class: 'card' },
          el(
            'p',
            { class: 'screen-sub' },
            currentQuery ? t('public.noMatches', { query: currentQuery }, lang) : t('stock.empty', {}, lang)
          )
        )
      );
      return;
    }

    countLine.textContent = t('public.resultsCount', { shown: allLoaded.length, total }, lang);
    showMoreBtn.hidden = allLoaded.length >= total;

    const thead = el(
      'thead',
      {},
      el(
        'tr',
        {},
        el('th', { scope: 'col' }, t('public.colMedicine', {}, lang)),
        el('th', { scope: 'col' }, t('public.colStrength', {}, lang)),
        el('th', { scope: 'col' }, t('public.colForm', {}, lang)),
        el('th', { scope: 'col' }, t('public.colMaker', {}, lang)),
        el('th', { scope: 'col', class: 'num' }, t('public.colQty', {}, lang)),
        ...(isHospital
          ? [
              el('th', { scope: 'col', class: 'num' }, t('public.colPtr', {}, lang)),
              el('th', { scope: 'col', class: 'num' }, t('public.colPtc', {}, lang)),
            ]
          : [])
      )
    );

    const tbody = el('tbody');
    for (const m of allLoaded) {
      // The name link stretches over the whole row (.row-link), so tapping
      // anywhere on a medicine opens it.
      const nameLink = el('a', { class: 'row-link', href: `/app/stock/${m.id}`, 'data-link': '' }, m.brand_name);
      const nameCell = el('td', { class: 'cell-name' }, el('strong', {}, nameLink));
      if (m.generic_name) {
        nameCell.appendChild(el('span', { class: 'pub-med-generic' }, m.generic_name));
      }
      tbody.appendChild(
        el(
          'tr',
          {},
          nameCell,
          metaCell(m.strength),
          metaCell(m.dosage_form),
          metaCell(m.manufacturer),
          el('td', { class: 'num cell-qty', 'data-label': t('public.colQty', {}, lang) }, formatQty(m.on_hand)),
          ...(isHospital
            ? [
                el('td', { class: 'num cell-price', 'data-label': t('public.colPtr', {}, lang) }, formatPaise(m.ptr_paise)),
                el('td', { class: 'num cell-price', 'data-label': t('public.colPtc', {}, lang) }, formatPaise(m.ptc_paise)),
              ]
            : [])
        )
      );
    }

    listSlot.appendChild(el('div', { class: 'app-table-wrap' }, el('table', { class: 'app-table stack-table' }, thead, tbody)));
  }

  // Search and Show more share one loader, so a reply that comes back
  // after a newer search (or a page of an older query) is dropped.
  const fetchMedicines = latestOnly((params) => api.get(`/api/premises/${premises.id}/medicines?${params.toString()}`));

  async function loadPage(reset) {
    const params = new URLSearchParams({ limit: String(MEDICINE_PAGE_SIZE), offset: String(reset ? 0 : offset) });
    if (currentQuery) {
      params.set('q', currentQuery);
    }
    const reply = await fetchMedicines(params);
    if (!reply.current) return;
    const res = reply.value;
    total = Number(res.total || 0);
    const items = Array.isArray(res.items) ? res.items : [];
    allLoaded = reset ? items : allLoaded.concat(items);
    offset = allLoaded.length;
    renderHeader(premises);
    renderTable();
  }

  searchInput.addEventListener(
    'input',
    debounce(async () => {
      currentQuery = searchInput.value.trim();
      try {
        await loadPage(true);
        if (notice?.kind === 'error') {
          notice = null;
          renderNotice();
        }
      } catch (err) {
        notice = { kind: 'error', text: errorMessage(err, lang) };
        renderNotice();
      }
    }, 180)
  );

  showMoreBtn.addEventListener(
    'click',
    oncePending(showMoreBtn, async () => {
      try {
        await loadPage(false);
      } catch (err) {
        notice = { kind: 'error', text: errorMessage(err, lang) };
        renderNotice();
      }
    })
  );

  screen.appendChild(headerSlot);
  screen.appendChild(statusSlot);
  screen.appendChild(formSlot);
  screen.appendChild(
    el(
      'div',
      { class: 'field' },
      el('label', { for: 'stock-search-input' }, t('public.searchLabel', {}, lang)),
      searchInput
    )
  );
  screen.appendChild(countLine);
  screen.appendChild(listSlot);
  screen.appendChild(showMoreBtn);

  renderHeader(premises);
  await loadPage(true);
}
