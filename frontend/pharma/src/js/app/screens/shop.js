import { STATES, districtsForState } from '../../districts.js';
import { el, oncePending } from '../../dom.js';
import { errorMessage } from '../../errors.js';
import { getLang, t } from '../../i18n.js';
import { contactPhoneValue, limitToTenDigits, tenDigitPhone } from '../phone.js';
import { limitToSixDigits, pincodeValue } from '../pincode.js';

const PREFILL_KEY = 'maneeo-pharma-prefill';

function readPrefill() {
  try {
    const raw = sessionStorage.getItem(PREFILL_KEY);
    if (!raw) return { name: '', district: '' };
    const parsed = JSON.parse(raw);
    return {
      name: typeof parsed?.name === 'string' ? parsed.name : '',
      district: typeof parsed?.district === 'string' ? parsed.district : '',
    };
  } catch {
    return { name: '', district: '' };
  }
}

function clearPrefill() {
  try {
    sessionStorage.removeItem(PREFILL_KEY);
  } catch {
    // ignore
  }
}

function optValue(val) {
  const s = String(val || '').trim();
  return s ? s : null;
}

function publicUrlFor(slug) {
  const pharmaUrl = (document.body?.dataset?.pharmaUrl || window.location.origin).replace(/\/$/, '');
  return `${pharmaUrl}/p/${slug}`;
}

export async function render(root, ctx) {
  const lang = getLang();
  const { api, premises, createMode, navigate, refreshSession, setPremises } = ctx;
  const isCreate = Boolean(createMode || !premises);
  let currentPremises = premises;
  const prefill = isCreate ? readPrefill() : { name: '', district: '' };

  const title = isCreate ? t('shop.createTitle', {}, lang) : t('shop.editTitle', {}, lang);
  document.title = `${title} — ${t('brand.name', {}, lang)}`;

  root.textContent = '';
  const screen = el('section', { class: 'app-screen' });

  const head = el(
    'div',
    { class: 'screen-head' },
    el('h1', {}, title),
    isCreate ? el('p', { class: 'screen-sub' }, t('shop.createSubtitle', {}, lang)) : null
  );
  screen.appendChild(head);

  const statusSlot = el('div', { 'aria-live': 'polite' });
  screen.appendChild(statusSlot);

  const initial = isCreate
    ? {
        owner_name: '',
        name: prefill.name,
        pharmacy_type: 'retail',
        address_line1: '',
        address_line2: '',
        jurisdiction: 'IN-UP',
        city: prefill.district || '',
        district: prefill.district || '',
        pincode: '',
        contact_phone: ctx.session?.phone_number || '',
        contact_email: '',
      }
    : {
        owner_name: premises.owner_name || '',
        name: premises.name || '',
        pharmacy_type: premises.pharmacy_type || 'retail',
        address_line1: premises.address_line1 || '',
        address_line2: premises.address_line2 || '',
        jurisdiction: premises.jurisdiction || 'IN-UP',
        city: premises.city || '',
        district: premises.district || '',
        pincode: premises.pincode || '',
        contact_phone: premises.contact_phone || '',
        contact_email: premises.contact_email || '',
      };

  const ownerNameInput = el('input', {
    id: 'shop-owner-name',
    name: 'owner_name',
    type: 'text',
    class: 'input',
    maxlength: '255',
    required: true,
    autocomplete: 'name',
    value: initial.owner_name,
  });

  const nameInput = el('input', {
    id: 'shop-name',
    name: 'name',
    type: 'text',
    class: 'input',
    maxlength: '255',
    required: true,
    value: initial.name,
  });

  const retailRadio = el('input', {
    type: 'radio',
    name: 'pharmacy_type',
    value: 'retail',
    checked: initial.pharmacy_type !== 'hospital',
  });
  const hospitalRadio = el('input', {
    type: 'radio',
    name: 'pharmacy_type',
    value: 'hospital',
    checked: initial.pharmacy_type === 'hospital',
  });

  const typeFieldset = el(
    'fieldset',
    { class: 'radio-cards' },
    el('legend', { class: 'field-legend' }, t('shop.typeLabel', {}, lang)),
    el(
      'div',
      { class: 'radio-cards__grid' },
      el(
        'label',
        { class: 'radio-card' },
        retailRadio,
        el(
          'span',
          { class: 'radio-card__body' },
          el('strong', {}, t('common.retail', {}, lang)),
          el('span', { class: 'field-hint' }, t('shop.typeRetailDesc', {}, lang))
        )
      ),
      el(
        'label',
        { class: 'radio-card' },
        hospitalRadio,
        el(
          'span',
          { class: 'radio-card__body' },
          el('strong', {}, t('common.hospital', {}, lang)),
          el('span', { class: 'field-hint' }, t('shop.typeHospitalDesc', {}, lang))
        )
      )
    )
  );

  const addr1Input = el('input', {
    id: 'shop-addr1',
    name: 'address_line1',
    type: 'text',
    class: 'input',
    maxlength: '255',
    value: initial.address_line1,
  });
  const addr2Input = el('input', {
    id: 'shop-addr2',
    name: 'address_line2',
    type: 'text',
    class: 'input',
    maxlength: '255',
    value: initial.address_line2,
  });
  const cityInput = el('input', {
    id: 'shop-city',
    name: 'city',
    type: 'text',
    class: 'input',
    maxlength: '128',
    value: initial.city,
  });

  const stateSelect = el('select', { id: 'shop-state', name: 'jurisdiction', class: 'select' });
  const comingSoon = t('shop.stateComingSoon', {}, lang);
  for (const s of STATES) {
    const enabled = Array.isArray(s.districts) && s.districts.length > 0;
    const baseLabel = lang === 'hi' ? `${s.hi} (${s.en})` : s.en;
    const label = enabled ? baseLabel : `${baseLabel} ${comingSoon}`;
    stateSelect.appendChild(
      el('option', { value: s.code, selected: s.code === initial.jurisdiction, disabled: !enabled }, label)
    );
  }

  const districtSelect = el('select', { id: 'shop-district', name: 'district', class: 'select' });
  function populateDistricts(stateCode, selectedDistrict) {
    districtSelect.textContent = '';
    districtSelect.appendChild(el('option', { value: '' }, t('landing.districtPlaceholder', {}, lang)));
    for (const d of districtsForState(stateCode)) {
      const label = lang === 'hi' ? `${d.hi} (${d.en})` : d.en;
      districtSelect.appendChild(
        el('option', { value: d.en, selected: d.en === selectedDistrict }, label)
      );
    }
  }
  populateDistricts(stateSelect.value || initial.jurisdiction, initial.district);
  stateSelect.addEventListener('change', () => {
    populateDistricts(stateSelect.value, '');
  });

  const pincodeInput = el('input', {
    id: 'shop-pincode',
    name: 'pincode',
    type: 'text',
    inputmode: 'numeric',
    autocomplete: 'postal-code',
    pattern: '[1-9][0-9]{5}',
    class: 'input tabular',
    maxlength: '6',
    value: initial.pincode,
  });
  limitToSixDigits(pincodeInput);

  const phoneInput = el('input', {
    id: 'shop-phone',
    name: 'contact_phone',
    type: 'tel',
    inputmode: 'numeric',
    autocomplete: 'tel-national',
    pattern: '[0-9]{10}',
    class: 'input phone-input__field',
    placeholder: t('signin.phonePlaceholder', {}, lang),
    value: tenDigitPhone(initial.contact_phone),
  });
  limitToTenDigits(phoneInput);

  const emailInput = el('input', {
    id: 'shop-email',
    name: 'contact_email',
    type: 'email',
    class: 'input',
    maxlength: '255',
    value: initial.contact_email,
  });

  const linkHint = !isCreate
    ? el('span', { class: 'field-hint' }, t('shop.linkHint', { url: publicUrlFor(currentPremises.slug) }, lang))
    : null;

  const submitBtn = el(
    'button',
    { type: 'submit', class: 'btn btn-primary' },
    isCreate ? t('shop.createSubmit', {}, lang) : t('shop.saveSubmit', {}, lang)
  );

  const form = el(
    'form',
    { class: 'card app-form', novalidate: '' },
    el('div', { class: 'field' }, el('label', { for: 'shop-owner-name' }, t('shop.ownerNameLabel', {}, lang)), ownerNameInput),
    el('div', { class: 'field' }, el('label', { for: 'shop-name' }, t('shop.nameLabel', {}, lang)), nameInput, linkHint),
    typeFieldset,
    el('div', { class: 'field' }, el('label', { for: 'shop-addr1' }, t('shop.address1Label', {}, lang)), addr1Input),
    el('div', { class: 'field' }, el('label', { for: 'shop-addr2' }, t('shop.address2Label', {}, lang)), addr2Input),
    el(
      'div',
      { class: 'form-row' },
      el('div', { class: 'field' }, el('label', { for: 'shop-state' }, t('shop.stateLabel', {}, lang)), stateSelect),
      el('div', { class: 'field' }, el('label', { for: 'shop-district' }, t('shop.districtLabel', {}, lang)), districtSelect)
    ),
    el(
      'div',
      { class: 'form-row' },
      el('div', { class: 'field' }, el('label', { for: 'shop-city' }, t('shop.cityLabel', {}, lang)), cityInput),
      el('div', { class: 'field' }, el('label', { for: 'shop-pincode' }, t('shop.pincodeLabel', {}, lang)), pincodeInput)
    ),
    el(
      'div',
      { class: 'form-row' },
      el('div', { class: 'field' }, el('label', { for: 'shop-phone' }, t('shop.phoneLabel', {}, lang)),
        el(
          'div',
          { class: 'phone-input' },
          el('span', { class: 'phone-input__prefix', 'aria-hidden': 'true' }, '+91'),
          phoneInput
        )
      ),
      el('div', { class: 'field' }, el('label', { for: 'shop-email' }, t('shop.emailLabel', {}, lang)), emailInput)
    ),
    el(
      'div',
      { class: 'form-actions' },
      submitBtn,
      !isCreate
        ? el('a', { class: 'btn btn-ghost', href: '/app/', 'data-link': '' }, t('common.back', {}, lang))
        : null
    )
  );

  const doSave = oncePending(submitBtn, async () => {
    statusSlot.textContent = '';
    const trimmedOwnerName = ownerNameInput.value.trim();
    if (trimmedOwnerName.length < 2) {
      statusSlot.appendChild(
        el('div', { class: 'banner banner--error', role: 'alert' }, t('shop.ownerNameRequired', {}, lang))
      );
      ownerNameInput.focus();
      return;
    }

    const trimmedName = nameInput.value.trim();
    if (!trimmedName) {
      statusSlot.appendChild(
        el('div', { class: 'banner banner--error', role: 'alert' }, `${t('shop.nameLabel', {}, lang)} is required.`)
      );
      nameInput.focus();
      return;
    }

    const pincode = pincodeValue(pincodeInput.value);
    if (!pincode.ok) {
      statusSlot.appendChild(
        el('div', { class: 'banner banner--error', role: 'alert' }, t('shop.pincodeInvalid', {}, lang))
      );
      pincodeInput.focus();
      return;
    }

    const phone = contactPhoneValue(phoneInput.value);
    if (!phone.ok) {
      statusSlot.appendChild(el('div', { class: 'banner banner--error', role: 'alert' }, t('signin.invalidPhone', {}, lang)));
      phoneInput.focus();
      return;
    }

    const pharmacyType = hospitalRadio.checked ? 'hospital' : 'retail';
    const payload = {
      owner_name: trimmedOwnerName,
      name: trimmedName,
      pharmacy_type: pharmacyType,
      address_line1: optValue(addr1Input.value),
      address_line2: optValue(addr2Input.value),
      city: optValue(cityInput.value),
      district: optValue(districtSelect.value),
      pincode: pincode.value,
      contact_phone: phone.value,
      contact_email: optValue(emailInput.value),
    };

    try {
      if (isCreate) {
        payload.jurisdiction = stateSelect.value;
        const created = await api.post('/api/premises', payload);
        clearPrefill();
        await refreshSession(created.id);
        navigate('/app/', { replace: true });
      } else {
        const prevName = currentPremises.name;
        const prevSlug = currentPremises.slug;
        const updated = await api.patch(`/api/premises/${currentPremises.id}`, payload);
        currentPremises = updated;
        setPremises(updated);
        const slugChanged = updated.slug !== prevSlug;
        if (linkHint) {
          linkHint.textContent = t('shop.linkHint', { url: publicUrlFor(updated.slug) }, lang);
        }
        if (updated.name !== prevName || slugChanged) {
          await refreshSession(updated.id);
        }
        const renamedAfterPublish =
          updated.name !== prevName && !slugChanged && Boolean(updated.current_publication_id);
        if (renamedAfterPublish) {
          // The link moves when the new name is published, never before,
          // so the link and the page it opens always show the same name.
          statusSlot.appendChild(
            el(
              'div',
              { class: 'banner banner--warn', role: 'status' },
              el(
                'div',
                { class: 'banner__body' },
                el('p', {}, t('shop.renamePublishPending', {}, lang)),
                el(
                  'div',
                  { class: 'banner__actions' },
                  el('a', { class: 'btn btn-primary btn-sm', href: '/app/publish', 'data-link': '' }, t('shop.publishAgain', {}, lang))
                )
              )
            )
          );
        } else if (slugChanged) {
          const nextUrl = publicUrlFor(updated.slug);
          statusSlot.appendChild(
            el(
              'div',
              { class: 'banner banner--ok', role: 'status' },
              `${t('shop.saved', {}, lang)} ${t('shop.linkChangedUnpublished', { url: nextUrl }, lang)}`
            )
          );
        } else {
          statusSlot.appendChild(el('div', { class: 'banner banner--ok', role: 'status' }, t('shop.saved', {}, lang)));
        }
      }
    } catch (err) {
      statusSlot.appendChild(
        el('div', { class: 'banner banner--error', role: 'alert' }, errorMessage(err, lang))
      );
    }
  });

  form.addEventListener('submit', (e) => {
    e.preventDefault();
    doSave();
  });

  screen.appendChild(form);
  root.appendChild(screen);
}
