import { el, oncePending } from '../../dom.js';
import { errorMessage } from '../../errors.js';
import { getLang, t } from '../../i18n.js';
import { parseCsvPreview } from '../importflow.js';
import { MAX_UPLOAD_BYTES, SPREADSHEET_TYPES, checkFile } from '../upload.js';

export async function render(root, ctx) {
  const lang = getLang();
  const { api, premises, navigate, importPreviewCache } = ctx;
  document.title = `${t('import.title', {}, lang)} — ${t('brand.name', {}, lang)}`;

  root.textContent = '';
  const screen = el('section', { class: 'app-screen' });

  screen.appendChild(
    el(
      'div',
      { class: 'screen-head' },
      el('a', { class: 'btn btn-ghost btn-sm', href: '/app/stock', 'data-link': '' }, `← ${t('nav.stock', {}, lang)}`),
      el('h1', {}, t('import.title', {}, lang)),
      el('p', { class: 'screen-sub' }, t('import.subtitle', {}, lang))
    )
  );

  const errBox = el('div', { class: 'banner banner--error', role: 'alert', hidden: true });
  const showErr = (m) => {
    errBox.textContent = m;
    errBox.hidden = false;
  };

  let selectedFile = null;
  const fileInput = el('input', {
    id: 'import-file',
    type: 'file',
    class: 'input',
    accept: '.csv,.xlsx,text/csv,application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    required: true,
  });

  fileInput.addEventListener('change', () => {
    errBox.hidden = true;
    const f = fileInput.files?.[0] || null;
    if (!f) {
      selectedFile = null;
      return;
    }
    const check = checkFile(f, {
      maxBytes: MAX_UPLOAD_BYTES,
      types: SPREADSHEET_TYPES,
      extensions: ['.csv', '.xlsx'],
    });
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

  const incrementalRadio = el('input', {
    type: 'radio',
    name: 'mode',
    value: 'incremental',
    checked: true,
  });
  const replaceRadio = el('input', {
    type: 'radio',
    name: 'mode',
    value: 'full_replace',
  });

  const modeFieldset = el(
    'fieldset',
    { class: 'radio-cards' },
    el('legend', { class: 'field-legend' }, t('import.modeLabel', {}, lang)),
    el(
      'div',
      { class: 'radio-cards__grid' },
      el(
        'label',
        { class: 'radio-card' },
        incrementalRadio,
        el(
          'span',
          { class: 'radio-card__body' },
          el('strong', {}, t('import.modeMerge', {}, lang)),
          el('span', { class: 'field-hint' }, t('import.modeMergeDesc', {}, lang))
        )
      ),
      el(
        'label',
        { class: 'radio-card' },
        replaceRadio,
        el(
          'span',
          { class: 'radio-card__body' },
          el('strong', {}, t('import.modeReplace', {}, lang)),
          el('span', { class: 'field-hint' }, t('import.modeReplaceDesc', {}, lang))
        )
      )
    )
  );

  const uploadBtn = el('button', { type: 'submit', class: 'btn btn-primary' }, t('import.upload', {}, lang));

  const form = el(
    'form',
    { class: 'card app-form', novalidate: '' },
    errBox,
    el('div', { class: 'field' }, el('label', { for: 'import-file' }, t('import.fileLabel', {}, lang)), fileInput),
    modeFieldset,
    el('div', { class: 'form-actions' }, uploadBtn)
  );

  const doUpload = oncePending(uploadBtn, async () => {
    errBox.hidden = true;
    if (!selectedFile) {
      showErr(t('import.fileLabel', {}, lang));
      fileInput.focus();
      return;
    }
    uploadBtn.textContent = t('import.uploading', {}, lang);
    try {
      const mode = replaceRadio.checked ? 'full_replace' : 'incremental';
      let sampleRows = null;
      if (selectedFile.name.toLowerCase().endsWith('.csv') || selectedFile.type === 'text/csv') {
        try {
          const text = await selectedFile.text();
          sampleRows = parseCsvPreview(text, 11);
        } catch {
          sampleRows = null;
        }
      }
      const fd = new FormData();
      fd.append('mode', mode);
      fd.append('file', selectedFile);
      const preview = await api.upload(`/api/premises/${premises.id}/imports`, fd);
      if (importPreviewCache) {
        importPreviewCache.set(preview.job_id, {
          ...preview,
          id: preview.job_id,
          status: 'previewed',
          filename: selectedFile.name,
          sampleRows,
        });
      }
      navigate(`/app/import/${preview.job_id}`);
    } catch (err) {
      showErr(errorMessage(err, lang));
    } finally {
      uploadBtn.textContent = t('import.upload', {}, lang);
    }
  });

  form.addEventListener('submit', (e) => {
    e.preventDefault();
    doUpload();
  });

  screen.appendChild(form);
  root.appendChild(screen);
}
