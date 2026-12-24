import { el, oncePending } from '../../dom.js';
import { dateInputAttrs, dateValue, limitToTypedDate } from '../dateInput.js';
import { errorMessage } from '../../errors.js';
import { formatDate } from '../../format.js';
import { getLang, t } from '../../i18n.js';
import { DOC_TYPES, MAX_UPLOAD_BYTES, checkFile, uploadPremisesFile } from '../upload.js';

function showConfirmDialog(root, title, body, confirmText, lang) {
  return new Promise((resolve) => {
    const dlg = el(
      'dialog',
      { class: 'app-dialog' },
      el('h2', {}, title),
      el('p', {}, body),
      el(
        'div',
        { class: 'app-dialog__actions' },
        el(
          'button',
          {
            type: 'button',
            class: 'btn btn-secondary btn-sm',
            onClick: () => {
              dlg.close();
              dlg.remove();
              resolve(false);
            },
          },
          t('common.cancel', {}, lang)
        ),
        el(
          'button',
          {
            type: 'button',
            class: 'btn btn-danger btn-sm',
            onClick: () => {
              dlg.close();
              dlg.remove();
              resolve(true);
            },
          },
          confirmText
        )
      )
    );
    dlg.addEventListener('cancel', () => {
      dlg.remove();
      resolve(false);
    });
    root.appendChild(dlg);
    dlg.showModal();
  });
}

export async function render(root, ctx) {
  const lang = getLang();
  const { api, premises } = ctx;
  document.title = `${t('prices.title', {}, lang)} — ${t('brand.name', {}, lang)}`;

  root.textContent = '';
  const screen = el('section', { class: 'app-screen' });
  screen.appendChild(el('p', { class: 'screen-sub' }, t('common.loading', {}, lang)));
  root.appendChild(screen);

  let notice = null;

  async function refresh() {
    const data = await api.get(`/api/premises/${premises.id}/price-lists?limit=200`);
    draw(Array.isArray(data?.items) ? data.items : []);
  }

  function draw(items) {
    screen.textContent = '';

    screen.appendChild(
      el('div', { class: 'screen-head' }, el('h1', {}, t('prices.title', {}, lang)))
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

    // Upload form
    const formErr = el('div', { class: 'banner banner--error', role: 'alert', hidden: true });
    const showErr = (m) => {
      formErr.textContent = m;
      formErr.hidden = false;
    };

    const makerInput = el('input', { id: 'pl-maker', type: 'text', class: 'input', maxlength: '255', required: true });
    const titleInput = el('input', { id: 'pl-title', type: 'text', class: 'input', maxlength: '255' });
    const versionInput = el('input', { id: 'pl-version', type: 'text', class: 'input', maxlength: '128' });
    const effectiveInput = el('input', dateInputAttrs('pl-effective', null));
    limitToTypedDate(effectiveInput);
    let selectedFile = null;
    const fileInput = el('input', {
      id: 'pl-file',
      type: 'file',
      class: 'input',
      accept: '.pdf,.jpg,.jpeg,.png,application/pdf,image/jpeg,image/png',
      required: true,
    });

    fileInput.addEventListener('change', () => {
      formErr.hidden = true;
      const f = fileInput.files?.[0] || null;
      if (!f) {
        selectedFile = null;
        return;
      }
      const check = checkFile(f, { maxBytes: MAX_UPLOAD_BYTES, types: DOC_TYPES });
      if (check === 'too_large') {
        selectedFile = null;
        fileInput.value = '';
        showErr(t('errors.fileTooLarge', {}, lang));
        return;
      }
      if (check === 'bad_type') {
        selectedFile = null;
        fileInput.value = '';
        showErr(t('errors.fileBadType', {}, lang));
        return;
      }
      selectedFile = f;
    });

    const uploadBtn = el('button', { type: 'submit', class: 'btn btn-primary' }, t('prices.add', {}, lang));

    const form = el(
      'form',
      { class: 'card app-form', novalidate: '' },
      el('h2', {}, t('prices.add', {}, lang)),
      formErr,
      el(
        'div',
        { class: 'form-row' },
        el('div', { class: 'field' }, el('label', { for: 'pl-maker' }, t('prices.makerLabel', {}, lang)), makerInput),
        el('div', { class: 'field' }, el('label', { for: 'pl-title' }, t('prices.titleLabel', {}, lang)), titleInput)
      ),
      el(
        'div',
        { class: 'form-row' },
        el('div', { class: 'field' }, el('label', { for: 'pl-version' }, t('prices.versionLabel', {}, lang)), versionInput),
        el('div', { class: 'field' }, el('label', { for: 'pl-effective' }, t('prices.effectiveLabel', {}, lang)), effectiveInput)
      ),
      el('div', { class: 'field' }, el('label', { for: 'pl-file' }, t('prices.fileLabel', {}, lang)), fileInput),
      el('div', { class: 'form-actions' }, uploadBtn)
    );

    const doUpload = oncePending(uploadBtn, async () => {
      formErr.hidden = true;
      const maker = makerInput.value.trim();
      if (!maker) {
        showErr(`${t('prices.makerLabel', {}, lang)} is required.`);
        makerInput.focus();
        return;
      }
      if (!selectedFile) {
        showErr(t('prices.fileLabel', {}, lang));
        fileInput.focus();
        return;
      }
      const effectiveFrom = dateValue(effectiveInput.value);
      if (!effectiveFrom.ok) {
        showErr(t('errors.invalidDate', {}, lang));
        effectiveInput.focus();
        return;
      }
      try {
        const uploaded = await uploadPremisesFile(api, premises.id, 'price_list', selectedFile);
        const title = titleInput.value.trim() || `${maker} Price List`;
        await api.post(`/api/premises/${premises.id}/price-lists`, {
          manufacturer: maker,
          title,
          version_label: versionInput.value.trim() || null,
          effective_from: effectiveFrom.value,
          file_id: uploaded.id,
          is_public: true,
        });
        notice = { kind: 'ok', text: t('prices.saved', {}, lang) };
        await refresh();
      } catch (err) {
        showErr(errorMessage(err, lang));
      }
    });

    form.addEventListener('submit', (e) => {
      e.preventDefault();
      doUpload();
    });

    screen.appendChild(form);

    // Existing list
    if (items.length === 0) {
      screen.appendChild(el('div', { class: 'card' }, el('p', { class: 'screen-sub' }, t('prices.empty', {}, lang))));
      return;
    }

    const grid = el('div', { class: 'item-grid' });
    for (const pl of items) {
      const subParts = [pl.title, pl.version_label, pl.effective_from ? formatDate(pl.effective_from, lang) : null].filter(Boolean);
      const delBtn = el('button', { type: 'button', class: 'btn btn-ghost btn-sm' }, t('common.delete', {}, lang));
      delBtn.addEventListener(
        'click',
        oncePending(delBtn, async () => {
          const ok = await showConfirmDialog(
            root,
            t('common.delete', {}, lang),
            t('prices.deleteConfirm', {}, lang),
            t('common.delete', {}, lang),
            lang
          );
          if (!ok) return;
          try {
            await api.del(`/api/premises/${premises.id}/price-lists/${pl.id}`);
            notice = null;
            await refresh();
          } catch (err) {
            notice = { kind: 'error', text: errorMessage(err, lang) };
            draw(items);
          }
        })
      );

      grid.appendChild(
        el(
          'article',
          { class: 'card item-card' },
          el('strong', {}, pl.manufacturer),
          subParts.length ? el('p', { class: 'screen-sub' }, subParts.join(' · ')) : null,
          el(
            'div',
            { class: 'item-card__actions' },
            el(
              'button',
              {
                type: 'button',
                class: 'btn btn-secondary btn-sm',
                onClick: () => api.download(`/api/premises/${premises.id}/files/${pl.file_id}`, `${pl.manufacturer}-price-list`),
              },
              t('common.download', {}, lang)
            ),
            delBtn
          )
        )
      );
    }
    screen.appendChild(grid);
  }

  await refresh();
}
