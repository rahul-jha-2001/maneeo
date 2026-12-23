import { el, oncePending } from '../../dom.js';
import { dateInputAttrs, dateValue, limitToTypedDate } from '../dateInput.js';
import { errorMessage } from '../../errors.js';
import { formatDate } from '../../format.js';
import { getLang, t } from '../../i18n.js';
import { DOC_TYPES, MAX_UPLOAD_BYTES, checkFile, loadPrivateImage, uploadPremisesFile } from '../upload.js';

function isExpiredDate(isoDate) {
  if (!isoDate) return false;
  const todayIst = new Intl.DateTimeFormat('en-CA', { timeZone: 'Asia/Kolkata' }).format(new Date());
  return String(isoDate).slice(0, 10) < todayIst;
}

function licenceTypeLabel(type) {
  if (type === 'form_20') return 'Form 20';
  if (type === 'form_21') return 'Form 21';
  return 'Other';
}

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
  document.title = `${t('licences.title', {}, lang)} — ${t('brand.name', {}, lang)}`;

  root.textContent = '';
  const screen = el('section', { class: 'app-screen' });
  screen.appendChild(el('p', { class: 'screen-sub' }, t('common.loading', {}, lang)));
  root.appendChild(screen);

  let editing = null;
  let formOpen = false;
  let notice = null;

  async function refresh() {
    const data = await api.get(`/api/premises/${premises.id}/licences?limit=200`);
    const items = Array.isArray(data?.items) ? data.items : [];
    draw(items);
  }

  function draw(items) {
    screen.textContent = '';

    const addBtn = el(
      'button',
      {
        type: 'button',
        class: 'btn btn-primary',
        onClick: () => {
          editing = null;
          formOpen = true;
          notice = null;
          draw(items);
        },
      },
      t('licences.add', {}, lang)
    );

    screen.appendChild(
      el(
        'div',
        { class: 'screen-head screen-head--row' },
        el('div', {}, el('h1', {}, t('licences.title', {}, lang))),
        el('div', { class: 'screen-head__actions' }, addBtn)
      )
    );

    if (notice) {
      screen.appendChild(
        el(
          'div',
          { class: `banner ${notice.kind === 'error' ? 'banner--error' : 'banner--ok'}`, role: notice.kind === 'error' ? 'alert' : 'status' },
          notice.text
        )
      );
    }

    if (formOpen) {
      screen.appendChild(buildForm(editing, items));
    }

    if (items.length === 0) {
      screen.appendChild(el('div', { class: 'card' }, el('p', { class: 'screen-sub' }, t('licences.empty', {}, lang))));
      return;
    }

    const grid = el('div', { class: 'item-grid' });
    for (const lic of items) {
      const expired = isExpiredDate(lic.valid_until);
      const isInactive = lic.status !== 'active';

      const statusChip = isInactive
        ? el('span', { class: 'status-chip status-chip--neutral' }, t('common.retired', {}, lang))
        : expired
          ? el('span', { class: 'status-chip status-chip--stale' }, t('common.expired', {}, lang))
          : el('span', { class: 'status-chip status-chip--ready' }, t('common.active', {}, lang));

      const facts = el(
        'dl',
        { class: 'item-card__facts' },
        el('dt', {}, t('licences.holderShort', {}, lang)),
        el('dd', {}, lic.holder_name)
      );
      if (lic.valid_until) {
        facts.append(
          el('dt', {}, t('licences.validUntilLabel', {}, lang)),
          el('dd', { class: expired && !isInactive ? 'tabular is-warn' : 'tabular' }, formatDate(lic.valid_until, lang))
        );
      }

      const card = el(
        'article',
        { class: 'card item-card' },
        el(
          'div',
          { class: 'item-card__head' },
          el('span', { class: 'status-chip status-chip--neutral' }, licenceTypeLabel(lic.licence_type)),
          statusChip
        ),
        el('h2', { class: 'item-card__title tabular' }, lic.number),
        facts
      );

      const actions = el('div', { class: 'item-card__footer-group' });
      const removals = el('div', { class: 'item-card__footer-group' });
      actions.appendChild(
        el(
          'button',
          {
            type: 'button',
            class: 'btn btn-secondary btn-sm',
            onClick: () => {
              editing = lic;
              formOpen = true;
              notice = null;
              draw(items);
            },
          },
          t('common.edit', {}, lang)
        )
      );
      if (lic.document_file_id) {
        actions.appendChild(
          el(
            'button',
            {
              type: 'button',
              class: 'btn btn-secondary btn-sm',
              onClick: () => api.download(`/api/premises/${premises.id}/files/${lic.document_file_id}`, `licence-${lic.number}`),
            },
            t('common.download', {}, lang)
          )
        );
      }

      if (!isInactive) {
        const retireBtn = el('button', { type: 'button', class: 'btn btn-ghost btn-sm' }, t('licences.retire', {}, lang));
        retireBtn.addEventListener(
          'click',
          oncePending(retireBtn, async () => {
            const ok = await showConfirmDialog(
              root,
              t('licences.retire', {}, lang),
              t('licences.retireConfirm', {}, lang),
              t('licences.retire', {}, lang),
              lang
            );
            if (!ok) return;
            try {
              await api.patch(`/api/premises/${premises.id}/licences/${lic.id}`, { status: 'inactive' });
              notice = { kind: 'ok', text: t('licences.saved', {}, lang) };
              await refresh();
            } catch (err) {
              notice = { kind: 'error', text: errorMessage(err, lang) };
              draw(items);
            }
          })
        );
        removals.appendChild(retireBtn);
      }

      const delBtn = el('button', { type: 'button', class: 'btn btn-ghost-danger btn-sm' }, t('common.delete', {}, lang));
      delBtn.addEventListener(
        'click',
        oncePending(delBtn, async () => {
          const ok = await showConfirmDialog(
            root,
            t('common.delete', {}, lang),
            `${licenceTypeLabel(lic.licence_type)} — ${lic.number}`,
            t('common.delete', {}, lang),
            lang
          );
          if (!ok) return;
          try {
            await api.del(`/api/premises/${premises.id}/licences/${lic.id}`);
            notice = null;
            await refresh();
          } catch (err) {
            notice = { kind: 'error', text: errorMessage(err, lang) };
            draw(items);
          }
        })
      );
      removals.appendChild(delBtn);

      card.appendChild(el('div', { class: 'item-card__footer' }, actions, removals));
      grid.appendChild(card);
    }

    screen.appendChild(grid);
  }

  function buildForm(current, items) {
    let selectedType = current?.licence_type || 'form_20';
    let selectedFile = null;

    const formErr = el('div', { class: 'banner banner--error', role: 'alert', hidden: true });
    const showErr = (msg) => {
      formErr.textContent = msg;
      formErr.hidden = false;
    };

    const form20Btn = el('button', { type: 'button', 'aria-pressed': selectedType === 'form_20' ? 'true' : 'false' }, 'Form 20');
    const form21Btn = el('button', { type: 'button', 'aria-pressed': selectedType === 'form_21' ? 'true' : 'false' }, 'Form 21');
    const syncType = (next) => {
      selectedType = next;
      form20Btn.setAttribute('aria-pressed', next === 'form_20' ? 'true' : 'false');
      form21Btn.setAttribute('aria-pressed', next === 'form_21' ? 'true' : 'false');
    };
    form20Btn.addEventListener('click', () => syncType('form_20'));
    form21Btn.addEventListener('click', () => syncType('form_21'));

    const numberInput = el('input', {
      id: 'lic-number',
      type: 'text',
      class: 'input',
      maxlength: '128',
      required: true,
      value: current?.number || '',
    });
    const holderInput = el('input', {
      id: 'lic-holder',
      type: 'text',
      class: 'input',
      maxlength: '255',
      required: true,
      value: current?.holder_name || '',
    });
    const issuedInput = el('input', dateInputAttrs('lic-issued', current?.issued_on));
    const validUntilInput = el('input', dateInputAttrs('lic-valid-until', current?.valid_until));
    limitToTypedDate(issuedInput);
    limitToTypedDate(validUntilInput);

    const previewBox = el('div', { class: 'field' });
    if (current?.document_file_id) {
      const existingImg = el('img', { class: 'doc-preview-img', alt: current.number });
      loadPrivateImage(api, `/api/premises/${premises.id}/files/${current.document_file_id}`, existingImg);
      previewBox.appendChild(existingImg);
    }

    const fileInput = el('input', {
      id: 'lic-scan',
      type: 'file',
      class: 'input',
      accept: '.jpg,.jpeg,.png,.pdf,image/jpeg,image/png,application/pdf',
    });

    fileInput.addEventListener('change', () => {
      formErr.hidden = true;
      previewBox.textContent = '';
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
      if (f.type.startsWith('image/')) {
        const url = URL.createObjectURL(f);
        const img = el('img', { class: 'doc-preview-img', src: url, alt: f.name });
        img.addEventListener('load', () => URL.revokeObjectURL(url), { once: true });
        previewBox.appendChild(img);
      } else {
        previewBox.appendChild(el('p', { class: 'field-hint' }, f.name));
      }
    });

    const saveBtn = el('button', { type: 'submit', class: 'btn btn-primary' }, t('common.save', {}, lang));
    const cancelBtn = el(
      'button',
      {
        type: 'button',
        class: 'btn btn-ghost',
        onClick: () => {
          formOpen = false;
          editing = null;
          draw(items);
        },
      },
      t('common.cancel', {}, lang)
    );

    const form = el(
      'form',
      { class: 'card app-form', novalidate: '' },
      el('h2', {}, current ? t('licences.edit', {}, lang) : t('licences.add', {}, lang)),
      formErr,
      el(
        'div',
        { class: 'field' },
        el('span', { class: 'field-legend' }, t('licences.formLabel', {}, lang)),
        el('div', { class: 'segmented', role: 'group', 'aria-label': t('licences.formLabel', {}, lang) }, form20Btn, form21Btn)
      ),
      el(
        'div',
        { class: 'form-row' },
        el('div', { class: 'field' }, el('label', { for: 'lic-number' }, t('licences.numberLabel', {}, lang)), numberInput),
        el('div', { class: 'field' }, el('label', { for: 'lic-holder' }, t('licences.holderLabel', {}, lang)), holderInput)
      ),
      el(
        'div',
        { class: 'form-row' },
        el('div', { class: 'field' }, el('label', { for: 'lic-issued' }, t('licences.validFromLabel', {}, lang)), issuedInput),
        el('div', { class: 'field' }, el('label', { for: 'lic-valid-until' }, t('licences.validUntilLabel', {}, lang)), validUntilInput)
      ),
      el(
        'div',
        { class: 'field' },
        el('label', { for: 'lic-scan' }, t('licences.scanLabel', {}, lang)),
        fileInput,
        previewBox
      ),
      el('div', { class: 'form-actions' }, saveBtn, cancelBtn)
    );

    const doSubmit = oncePending(saveBtn, async () => {
      formErr.hidden = true;
      const num = numberInput.value.trim();
      const holder = holderInput.value.trim();
      if (!num || !holder) {
        showErr(`${t('licences.numberLabel', {}, lang)} & ${t('licences.holderLabel', {}, lang)} required.`);
        return;
      }
      const issuedOn = dateValue(issuedInput.value);
      const validUntil = dateValue(validUntilInput.value);
      if (!issuedOn.ok || !validUntil.ok) {
        showErr(t('errors.invalidDate', {}, lang));
        (issuedOn.ok ? validUntilInput : issuedInput).focus();
        return;
      }
      try {
        let documentFileId = current?.document_file_id || null;
        if (selectedFile) {
          const uploaded = await uploadPremisesFile(api, premises.id, 'licence_document', selectedFile);
          documentFileId = uploaded.id;
        }
        const body = {
          licence_type: selectedType,
          number: num,
          holder_name: holder,
          issued_on: issuedOn.value,
          valid_until: validUntil.value,
          document_file_id: documentFileId,
        };
        if (current) {
          await api.patch(`/api/premises/${premises.id}/licences/${current.id}`, body);
        } else {
          body.status = 'active';
          await api.post(`/api/premises/${premises.id}/licences`, body);
        }
        formOpen = false;
        editing = null;
        notice = { kind: 'ok', text: t('licences.saved', {}, lang) };
        await refresh();
      } catch (err) {
        showErr(errorMessage(err, lang));
      }
    });

    form.addEventListener('submit', (e) => {
      e.preventDefault();
      doSubmit();
    });

    return form;
  }

  await refresh();
}
