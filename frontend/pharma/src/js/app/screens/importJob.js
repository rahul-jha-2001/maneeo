import { el, oncePending } from '../../dom.js';
import { errorMessage } from '../../errors.js';
import { getLang, t } from '../../i18n.js';
import { importActions } from '../importflow.js';

export { importActions };

function showFullReplaceDialog(root, unlistedCount, lang) {
  return new Promise((resolve) => {
    const dlg = el(
      'dialog',
      { class: 'app-dialog', id: 'full-replace-dialog' },
      el('h2', {}, t('import.replaceDialogTitle', {}, lang)),
      el('p', {}, t('import.replaceDialogBody', { count: unlistedCount }, lang)),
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
            id: 'confirm-replace-yes',
            onClick: () => {
              dlg.close();
              dlg.remove();
              resolve(true);
            },
          },
          t('import.replaceConfirmBtn', {}, lang)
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
  const { api, premises, params, importPreviewCache, refreshPremises } = ctx;
  const jobId = params?.jobId;
  document.title = `${t('import.jobTitle', {}, lang)} — ${t('brand.name', {}, lang)}`;

  root.textContent = '';
  const screen = el('section', { class: 'app-screen' });
  screen.appendChild(el('p', { class: 'screen-sub' }, t('common.loading', {}, lang)));
  root.appendChild(screen);

  const cached = importPreviewCache?.get(jobId) || null;
  const fetched = await api.get(`/api/premises/${premises.id}/imports/${jobId}`);
  const job = {
    ...(cached || {}),
    ...fetched,
    unlisted_count: cached?.unlisted_count ?? 0,
    new_medicines: cached?.new_medicines,
    updated_medicines: cached?.updated_medicines,
    sampleRows: cached?.sampleRows || null,
  };

  function draw(currentJob, confirmResult = null, errMsg = null) {
    screen.textContent = '';
    const actions = importActions(currentJob);

    screen.appendChild(
      el(
        'div',
        { class: 'screen-head screen-head--row' },
        el(
          'div',
          {},
          el('a', { class: 'btn btn-ghost btn-sm', href: '/app/import', 'data-link': '' }, `← ${t('import.title', {}, lang)}`),
          el('h1', {}, t('import.jobTitle', {}, lang)),
          el(
            'p',
            { class: 'screen-sub tabular' },
            `${currentJob.mode === 'full_replace' ? t('import.modeReplace', {}, lang) : t('import.modeMerge', {}, lang)} — ${currentJob.row_count} rows`
          )
        )
      )
    );

    if (errMsg) {
      screen.appendChild(el('div', { class: 'banner banner--error', role: 'alert' }, errMsg));
    }

    // Completed summary
    const doneResult = confirmResult || (currentJob.status === 'applied' ? currentJob.result : null);
    if (doneResult) {
      screen.appendChild(
        el(
          'div',
          { class: 'card app-form' },
          el('h2', {}, t('import.doneTitle', {}, lang)),
          el(
            'p',
            { class: 'tabular' },
            `Created: ${doneResult.created ?? 0} · Updated: ${doneResult.updated ?? 0} · Movements: ${doneResult.movements ?? 0} · Zeroed: ${doneResult.zeroed ?? 0}`
          ),
          el(
            'div',
            { class: 'form-actions' },
            el('a', { class: 'btn btn-primary', href: '/app/stock', 'data-link': '' }, t('import.backToStock', {}, lang))
          )
        )
      );
      return;
    }

    // Duplicate warning
    if (currentJob.duplicate_of_job_id) {
      screen.appendChild(
        el('div', { class: 'banner banner--warn', role: 'status' }, t('import.duplicateFile', {}, lang))
      );
    }

    // Summary counts
    const summaryBits = [`Rows: ${currentJob.row_count}`];
    if (typeof currentJob.new_medicines === 'number') summaryBits.push(`New: ${currentJob.new_medicines}`);
    if (typeof currentJob.updated_medicines === 'number') summaryBits.push(`Updated: ${currentJob.updated_medicines}`);
    if (currentJob.mode === 'full_replace' && typeof currentJob.unlisted_count === 'number') {
      summaryBits.push(`Unlisted to zero: ${currentJob.unlisted_count}`);
    }
    screen.appendChild(el('div', { class: 'card tabular' }, el('p', {}, summaryBits.join('  ·  '))));

    // Detected column mapping
    const mappingEntries = Object.entries(currentJob.mapping || {});
    if (mappingEntries.length > 0) {
      const mapRow = el('div', { class: 'screen-head__actions' });
      for (const [field, colIdx] of mappingEntries) {
        mapRow.appendChild(el('span', { class: 'status-chip status-chip--ready tabular' }, `${field}: col ${colIdx + 1}`));
      }
      screen.appendChild(
        el('div', { class: 'card app-form' }, el('h2', {}, t('import.mappingTitle', {}, lang)), mapRow)
      );
    }

    // Local preview of first rows (when available from CSV upload)
    if (Array.isArray(currentJob.sampleRows) && currentJob.sampleRows.length > 1) {
      const [hdr, ...dataRows] = currentJob.sampleRows;
      const thead = el('thead', {}, el('tr', {}, ...hdr.map((h) => el('th', { scope: 'col' }, h))));
      const tbody = el(
        'tbody',
        {},
        ...dataRows.slice(0, 10).map((r) => el('tr', {}, ...hdr.map((_, idx) => el('td', {}, r[idx] || '—'))))
      );
      screen.appendChild(
        el(
          'div',
          { class: 'app-screen' },
          el('h2', {}, t('import.previewTitle', {}, lang)),
          el('div', { class: 'app-table-wrap' }, el('table', { class: 'app-table' }, thead, tbody))
        )
      );
    }

    // Row errors + errors.csv download
    if (currentJob.error_count > 0) {
      const dlBtn = el(
        'button',
        {
          type: 'button',
          class: 'btn btn-secondary btn-sm',
          id: 'download-errors-csv',
          onClick: () =>
            api.download(`/api/premises/${premises.id}/imports/${currentJob.id}/errors.csv`, `import-errors-${currentJob.id}.csv`),
        },
        t('import.downloadErrors', {}, lang)
      );

      const errTbody = el(
        'tbody',
        {},
        ...(currentJob.errors || []).map((e) =>
          el('tr', {}, el('td', { class: 'num' }, String(e.row)), el('td', {}, e.column), el('td', {}, e.message))
        )
      );

      screen.appendChild(
        el(
          'div',
          { class: 'card app-form' },
          el(
            'div',
            { class: 'item-card__head' },
            el('strong', {}, t('import.rowErrors', { count: currentJob.error_count }, lang)),
            dlBtn
          ),
          el('p', { class: 'screen-sub' }, t('import.blockedErrors', {}, lang)),
          el(
            'div',
            { class: 'app-table-wrap' },
            el(
              'table',
              { class: 'app-table' },
              el('thead', {}, el('tr', {}, el('th', { class: 'num' }, 'Row'), el('th', {}, 'Column'), el('th', {}, 'Message'))),
              errTbody
            )
          )
        )
      );
    }

    // Confirm action bar
    const confirmBtn = el(
      'button',
      {
        type: 'button',
        id: 'import-confirm-btn',
        class: 'btn btn-primary',
        disabled: !actions.canConfirm,
      },
      t('import.confirm', {}, lang)
    );

    let allowDupCheck = null;
    if (currentJob.duplicate_of_job_id && actions.canConfirm) {
      allowDupCheck = el('input', { type: 'checkbox', id: 'allow-dup-check' });
    }

    const doConfirm = oncePending(confirmBtn, async () => {
      if (!actions.canConfirm) return;
      let zeroUnlisted = false;
      if (actions.needsSecondConfirm) {
        const ok = await showFullReplaceDialog(root, currentJob.unlisted_count, lang);
        if (!ok) return;
        zeroUnlisted = true;
      }
      try {
        const result = await api.post(`/api/premises/${premises.id}/imports/${currentJob.id}/confirm`, {
          zero_unlisted: zeroUnlisted,
          allow_duplicate: Boolean(allowDupCheck?.checked),
        });
        await refreshPremises();
        draw({ ...currentJob, status: 'applied', result }, result, null);
      } catch (err) {
        draw(currentJob, null, errorMessage(err, lang));
      }
    });

    confirmBtn.addEventListener('click', doConfirm);

    const footerCard = el('div', { class: 'card app-form' });
    if (!actions.canConfirm && actions.reason === 'has_errors') {
      footerCard.appendChild(el('p', { class: 'screen-sub' }, t('import.blockedErrors', {}, lang)));
    }
    if (allowDupCheck) {
      footerCard.appendChild(
        el(
          'label',
          { class: 'checkbox-row', for: 'allow-dup-check' },
          allowDupCheck,
          el('span', {}, 'Import this duplicate file anyway')
        )
      );
    }
    footerCard.appendChild(
      el(
        'div',
        { class: 'form-actions' },
        confirmBtn,
        el('a', { class: 'btn btn-ghost', href: '/app/stock', 'data-link': '' }, t('common.cancel', {}, lang))
      )
    );
    screen.appendChild(footerCard);
  }

  draw(job);
}
