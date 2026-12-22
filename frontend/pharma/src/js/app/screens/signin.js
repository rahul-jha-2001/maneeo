import { el, oncePending } from '../../dom.js';
import { getLang, setLang, t } from '../../i18n.js';
import { clearRecaptcha, confirmCode, isAuthConfigured, sendCode } from '../auth.js';
import { authErrorCode, authErrorKey } from '../authErrors.js';
import { limitToTenDigits, normalizeIndianPhone } from '../phone.js';

function reportAuthError(stage, code) {
  try {
    const req = fetch('/api/v1/auth/client-errors', {
      method: 'POST',
      keepalive: true,
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ stage, code }),
    });
    if (req && typeof req.catch === 'function') {
      req.catch(() => {});
    }
  } catch {
    // Reporting failures must never break sign-in.
  }
}

function buildLangToggle(lang) {
  return el(
    'div',
    { class: 'lang-toggle', role: 'group', 'aria-label': t('a11y.language', {}, lang) },
    el(
      'button',
      {
        type: 'button',
        'aria-pressed': lang === 'en' ? 'true' : 'false',
        onClick: () => setLang('en'),
      },
      'EN'
    ),
    el(
      'button',
      {
        type: 'button',
        'aria-pressed': lang === 'hi' ? 'true' : 'false',
        lang: 'hi', onClick: () => setLang('hi'),
      },
      'हिं'
    )
  );
}

export async function render(root, { onSignedIn } = {}) {
  const lang = getLang();
  document.title = `${t('signin.title', {}, lang)} — ${t('brand.name', {}, lang)}`;
  root.textContent = '';

  const whatsappHref = (document.body?.dataset?.whatsapp || '').trim();

  const topBar = el(
    'header',
    { class: 'signin-top' },
    el(
      'a',
      { class: 'pharma-brand', href: '/' },
      el('img', { class: 'pharma-brand__mark', src: '/icon.svg', alt: '', width: 30, height: 30 }),
      el('span', {}, t('brand.name', {}, lang))
    ),
    buildLangToggle(lang)
  );

  const card = el('section', { class: 'card signin-card', 'aria-labelledby': 'signin-heading' });
  card.appendChild(el('h1', { id: 'signin-heading' }, t('signin.title', {}, lang)));

  if (!isAuthConfigured()) {
    card.appendChild(el('p', { class: 'signin-not-ready' }, t('signin.notReady', {}, lang)));
    if (whatsappHref) {
      card.appendChild(
        el(
          'a',
          { class: 'btn btn-primary btn-full', href: whatsappHref, target: '_blank', rel: 'noopener' },
          t('common.whatsapp', {}, lang)
        )
      );
    }
    root.appendChild(el('main', { id: 'app-main', class: 'signin-shell' }, topBar, card));
    return;
  }

  card.appendChild(el('p', { class: 'signin-sub' }, t('signin.subtitle', {}, lang)));

  const errorBox = el('div', { class: 'banner banner--error', role: 'alert', hidden: true });
  card.appendChild(errorBox);

  const showError = (msg) => {
    errorBox.textContent = msg;
    errorBox.hidden = false;
  };
  const clearError = () => {
    errorBox.textContent = '';
    errorBox.hidden = true;
  };
  const handleAuthError = (stage, err) => {
    const code = authErrorCode(err);
    console.warn(`[signin] ${stage} failed: ${code}`);
    reportAuthError(stage, code);
    showError(t(authErrorKey(code, stage), {}, lang));
  };

  let confirmation = null;
  let activePhone = null;
  let resendTimerId = null;
  let resendLeft = 0;

  const stopTimer = () => {
    if (resendTimerId !== null) {
      clearInterval(resendTimerId);
      resendTimerId = null;
    }
  };

  // Step 1: Phone form
  const phoneInput = el('input', {
    id: 'signin-phone',
    name: 'phone',
    type: 'tel',
    inputmode: 'numeric',
    autocomplete: 'tel-national',
    pattern: '[0-9]{10}',
    class: 'input phone-input__field',
    placeholder: t('signin.phonePlaceholder', {}, lang),
    required: true,
  });
  limitToTenDigits(phoneInput);

  const sendBtn = el(
    'button',
    { id: 'signin-send-btn', type: 'submit', class: 'btn btn-primary btn-full' },
    t('signin.sendCode', {}, lang)
  );

  const phoneForm = el(
    'form',
    { class: 'app-form', novalidate: '' },
    el(
      'div',
      { class: 'field' },
      el('label', { for: 'signin-phone' }, t('signin.phoneLabel', {}, lang)),
      el(
        'div',
        { class: 'phone-input' },
        el('span', { class: 'phone-input__prefix', 'aria-hidden': 'true' }, '+91'),
        phoneInput
      )
    ),
    sendBtn
  );

  // Step 2: OTP form
  const otpHint = el('p', { class: 'field-hint' });
  const otpInput = el('input', {
    id: 'signin-otp',
    name: 'otp',
    type: 'text',
    inputmode: 'numeric',
    autocomplete: 'one-time-code',
    maxlength: '6',
    pattern: '[0-9]{6}',
    class: 'input otp-input',
    placeholder: '••••••',
    required: true,
    hidden: true,
  });

  const verifyBtn = el(
    'button',
    { id: 'signin-verify-btn', type: 'submit', class: 'btn btn-primary btn-full' },
    t('signin.verify', {}, lang)
  );

  const resendBtn = el(
    'button',
    { type: 'button', class: 'btn btn-ghost btn-sm', disabled: true },
    t('signin.resend', {}, lang)
  );

  const changePhoneBtn = el(
    'button',
    { type: 'button', class: 'btn btn-ghost btn-sm' },
    t('signin.changePhone', {}, lang)
  );

  const otpForm = el(
    'form',
    { class: 'app-form', hidden: true, novalidate: '' },
    otpHint,
    el(
      'div',
      { class: 'field' },
      el('label', { for: 'signin-otp' }, t('signin.otpLabel', {}, lang)),
      otpInput
    ),
    verifyBtn,
    el('div', { class: 'signin-otp-actions' }, resendBtn, changePhoneBtn)
  );

  const startResendCountdown = () => {
    stopTimer();
    resendLeft = 30;
    const sync = () => {
      if (resendLeft > 0) {
        resendBtn.disabled = true;
        resendBtn.textContent = t('signin.resendWait', { seconds: resendLeft }, lang);
      } else {
        resendBtn.disabled = false;
        resendBtn.textContent = t('signin.resend', {}, lang);
        stopTimer();
      }
    };
    sync();
    resendTimerId = setInterval(() => {
      resendLeft -= 1;
      sync();
    }, 1000);
  };

  const doSend = oncePending(sendBtn, async () => {
    clearError();
    const parsed = normalizeIndianPhone(phoneInput.value);
    if (!parsed) {
      showError(t('signin.invalidPhone', {}, lang));
      phoneInput.focus();
      return;
    }
    sendBtn.textContent = t('signin.sending', {}, lang);
    try {
      confirmation = await sendCode(parsed.e164, sendBtn);
      activePhone = parsed;
      phoneForm.hidden = true;
      otpForm.hidden = false;
      otpInput.hidden = false;
      otpInput.value = '';
      otpHint.textContent = t('signin.otpHint', { phone: parsed.digits }, lang);
      startResendCountdown();
      otpInput.focus();
    } catch (err) {
      handleAuthError('send', err);
    } finally {
      sendBtn.textContent = t('signin.sendCode', {}, lang);
    }
  });

  phoneForm.addEventListener('submit', (e) => {
    e.preventDefault();
    doSend();
  });

  const doResend = oncePending(resendBtn, async () => {
    if (!activePhone) return;
    clearError();
    try {
      confirmation = await sendCode(activePhone.e164, resendBtn);
      startResendCountdown();
      otpInput.focus();
    } catch (err) {
      handleAuthError('resend', err);
    }
  });

  resendBtn.addEventListener('click', () => {
    doResend();
  });

  changePhoneBtn.addEventListener('click', () => {
    stopTimer();
    clearRecaptcha();
    clearError();
    confirmation = null;
    otpForm.hidden = true;
    otpInput.hidden = true;
    phoneForm.hidden = false;
    phoneInput.focus();
  });

  const doVerify = oncePending(verifyBtn, async () => {
    clearError();
    const code = otpInput.value.replace(/\D/g, '');
    if (code.length !== 6 || !confirmation) {
      showError(t('signin.wrongCode', {}, lang));
      otpInput.focus();
      return;
    }
    verifyBtn.textContent = t('signin.verifying', {}, lang);
    try {
      await confirmCode(confirmation, code);
      stopTimer();
      clearRecaptcha();
      if (typeof onSignedIn === 'function') {
        await onSignedIn();
      }
    } catch (err) {
      handleAuthError('verify', err);
      otpInput.focus();
    } finally {
      verifyBtn.textContent = t('signin.verify', {}, lang);
    }
  });

  otpForm.addEventListener('submit', (e) => {
    e.preventDefault();
    doVerify();
  });

  card.appendChild(phoneForm);
  card.appendChild(otpForm);

  root.appendChild(el('main', { id: 'app-main', class: 'signin-shell' }, topBar, card));
}
