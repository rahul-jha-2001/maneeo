import { el, oncePending } from '../../dom.js';
import { errorMessage } from '../../errors.js';
import { getLang, t } from '../../i18n.js';
import { MAX_UPLOAD_BYTES, PHOTO_TYPES, checkFile, loadPrivateImage, uploadPremisesFile } from '../upload.js';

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
  document.title = `${t('pharmacists.title', {}, lang)} — ${t('brand.name', {}, lang)}`;

  root.textContent = '';
  const screen = el('section', { class: 'app-screen' });
  screen.appendChild(el('p', { class: 'screen-sub' }, t('common.loading', {}, lang)));
  root.appendChild(screen);

  let editing = null;
  let formOpen = false;
  let notice = null;

  async function refresh() {
    const data = await api.get(`/api/premises/${premises.id}/pharmacists?limit=200`);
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
      t('pharmacists.add', {}, lang)
    );

    screen.appendChild(
      el(
        'div',
        { class: 'screen-head screen-head--row' },
        el('div', {}, el('h1', {}, t('pharmacists.title', {}, lang))),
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
      screen.appendChild(el('div', { class: 'card' }, el('p', { class: 'screen-sub' }, t('pharmacists.empty', {}, lang))));
      return;
    }

    const grid = el('div', { class: 'item-grid' });
    for (const ph of items) {
      const hasConsent = Boolean(ph.publish_consent_at);
      const isInactive = ph.status !== 'active';

      const avatar = ph.photo_file_id
        ? el('img', { class: 'photo-preview-circle', alt: ph.name, width: 72, height: 72 })
        : el(
            'div',
            { class: 'pub-pharmacist-card__fallback', 'aria-hidden': 'true' },
            (ph.name || '?').split(/\s+/).filter(Boolean).slice(0, 2).map((w) => w[0].toUpperCase()).join('')
          );
      if (ph.photo_file_id) {
        loadPrivateImage(api, `/api/premises/${premises.id}/files/${ph.photo_file_id}`, avatar);
      }

      const card = el(
        'article',
        { class: 'card item-card' },
        el(
          'div',
          { class: 'item-card__head' },
          avatar,
          el(
            'span',
            { class: `status-chip ${isInactive ? 'status-chip--neutral' : 'status-chip--ready'}` },
            isInactive ? t('common.retired', {}, lang) : t('common.active', {}, lang)
          )
        ),
        el('h2', { class: 'item-card__title' }, ph.name),
        el(
          'dl',
          { class: 'item-card__facts' },
          el('dt', {}, t('pharmacists.regShort', {}, lang)),
          el('dd', { class: 'tabular' }, ph.registration_number),
          ph.council ? el('dt', {}, t('pharmacists.councilShort', {}, lang)) : null,
          ph.council ? el('dd', {}, ph.council) : null
        ),
        el(
          'span',
          { class: `status-chip ${hasConsent ? 'status-chip--ready' : 'status-chip--missing'}` },
          hasConsent ? t('pharmacists.consentGiven', {}, lang) : t('pharmacists.consentMissing', {}, lang)
        )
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
              editing = ph;
              formOpen = true;
              notice = null;
              draw(items);
            },
          },
          t('common.edit', {}, lang)
        )
      );

      if (!isInactive) {
        const retireBtn = el('button', { type: 'button', class: 'btn btn-ghost btn-sm' }, t('pharmacists.retire', {}, lang));
        retireBtn.addEventListener(
          'click',
          oncePending(retireBtn, async () => {
            const ok = await showConfirmDialog(
              root,
              t('pharmacists.retire', {}, lang),
              t('pharmacists.retireConfirm', {}, lang),
              t('pharmacists.retire', {}, lang),
              lang
            );
            if (!ok) return;
            try {
              await api.patch(`/api/premises/${premises.id}/pharmacists/${ph.id}`, { status: 'inactive' });
              notice = { kind: 'ok', text: t('pharmacists.saved', {}, lang) };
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
            `${ph.name} (${ph.registration_number})`,
            t('common.delete', {}, lang),
            lang
          );
          if (!ok) return;
          try {
            await api.del(`/api/premises/${premises.id}/pharmacists/${ph.id}`);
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
    let selectedFile = null;

    const formErr = el('div', { class: 'banner banner--error', role: 'alert', hidden: true });
    const showErr = (msg) => {
      formErr.textContent = msg;
      formErr.hidden = false;
    };

    const nameInput = el('input', {
      id: 'ph-name',
      type: 'text',
      class: 'input',
      maxlength: '255',
      required: true,
      value: current?.name || '',
    });
    const regInput = el('input', {
      id: 'ph-reg',
      type: 'text',
      class: 'input',
      maxlength: '128',
      required: true,
      value: current?.registration_number || '',
    });
    const councilInput = el('input', {
      id: 'ph-council',
      type: 'text',
      class: 'input',
      maxlength: '255',
      required: true,
      value: current?.council || 'UP Pharmacy Council',
    });

    const previewImg = el('img', {
      class: 'photo-preview-circle',
      alt: current?.name || '',
      width: 72,
      height: 72,
      hidden: !current?.photo_file_id,
    });
    if (current?.photo_file_id) {
      loadPrivateImage(api, `/api/premises/${premises.id}/files/${current.photo_file_id}`, previewImg);
    }

    const photoInput = el('input', {
      id: 'ph-photo',
      type: 'file',
      class: 'input',
      accept: '.jpg,.jpeg,.png,.webp,image/jpeg,image/png,image/webp',
    });

    photoInput.addEventListener('change', () => {
      formErr.hidden = true;
      const f = photoInput.files?.[0] || null;
      if (!f) {
        selectedFile = null;
        return;
      }
      const check = checkFile(f, { maxBytes: MAX_UPLOAD_BYTES, types: PHOTO_TYPES });
      if (check === 'too_large') {
        selectedFile = null;
        photoInput.value = '';
        showErr(t('errors.fileTooLarge', {}, lang));
        return;
      }
      if (check === 'bad_type') {
        selectedFile = null;
        photoInput.value = '';
        showErr(t('errors.fileBadType', {}, lang));
        return;
      }
      selectedFile = f;
      const url = URL.createObjectURL(f);
      previewImg.src = url;
      previewImg.hidden = false;
      previewImg.addEventListener('load', () => URL.revokeObjectURL(url), { once: true });
    });

    const consentCheckbox = el('input', {
      id: 'ph-consent',
      type: 'checkbox',
      checked: Boolean(current?.publish_consent_at),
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
      el('h2', {}, current ? t('pharmacists.edit', {}, lang) : t('pharmacists.add', {}, lang)),
      formErr,
      el(
        'div',
        { class: 'form-row' },
        el('div', { class: 'field' }, el('label', { for: 'ph-name' }, t('pharmacists.nameLabel', {}, lang)), nameInput),
        el('div', { class: 'field' }, el('label', { for: 'ph-reg' }, t('pharmacists.regLabel', {}, lang)), regInput)
      ),
      el('div', { class: 'field' }, el('label', { for: 'ph-council' }, t('pharmacists.councilLabel', {}, lang)), councilInput),
      el(
        'div',
        { class: 'field' },
        el('label', { for: 'ph-photo' }, t('pharmacists.photoLabel', {}, lang)),
        previewImg,
        photoInput
      ),
      el(
        'label',
        { class: 'checkbox-row', for: 'ph-consent' },
        consentCheckbox,
        el('span', {}, t('pharmacists.consentText', {}, lang))
      ),
      el('div', { class: 'form-actions' }, saveBtn, cancelBtn)
    );

    const doSubmit = oncePending(saveBtn, async () => {
      formErr.hidden = true;
      const name = nameInput.value.trim();
      const reg = regInput.value.trim();
      const council = councilInput.value.trim();
      if (!name || !reg || !council) {
        showErr(`${t('pharmacists.nameLabel', {}, lang)}, ${t('pharmacists.regLabel', {}, lang)}, ${t('pharmacists.councilLabel', {}, lang)} required.`);
        return;
      }
      try {
        let photoFileId = current?.photo_file_id || null;
        if (selectedFile) {
          const uploaded = await uploadPremisesFile(api, premises.id, 'pharmacist_photo', selectedFile);
          photoFileId = uploaded.id;
        }
        const body = {
          name,
          registration_number: reg,
          council,
          photo_file_id: photoFileId,
          publish_consent: consentCheckbox.checked,
        };
        if (current) {
          await api.patch(`/api/premises/${premises.id}/pharmacists/${current.id}`, body);
        } else {
          body.status = 'active';
          await api.post(`/api/premises/${premises.id}/pharmacists`, body);
        }
        formOpen = false;
        editing = null;
        notice = { kind: 'ok', text: t('pharmacists.saved', {}, lang) };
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
