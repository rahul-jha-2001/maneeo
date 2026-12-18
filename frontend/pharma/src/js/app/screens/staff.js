import { el, oncePending } from '../../dom.js';
import { errorMessage } from '../../errors.js';
import { formatDate } from '../../format.js';
import { getLang, t } from '../../i18n.js';

function normalizePhone(raw) {
  const digits = String(raw || '').replace(/\D/g, '');
  if (digits.length === 10 && /^[6-9]/.test(digits)) return `+91${digits}`;
  if (digits.length === 12 && digits.startsWith('91') && /^[6-9]/.test(digits.slice(2))) return `+${digits}`;
  return null;
}

function showRevokeDialog(root, label, lang) {
  return new Promise((resolve) => {
    const dlg = el(
      'dialog',
      { class: 'app-dialog' },
      el('h2', {}, t('staff.revoke', {}, lang)),
      el('p', {}, `${t('staff.revokeConfirm', {}, lang)} (${label})`),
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
          t('staff.revoke', {}, lang)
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
  const { api, premises, isOwner } = ctx;
  document.title = `${t('staff.title', {}, lang)} — ${t('brand.name', {}, lang)}`;

  root.textContent = '';
  const screen = el('section', { class: 'app-screen' });
  root.appendChild(screen);

  if (!isOwner()) {
    screen.appendChild(
      el(
        'div',
        { class: 'card app-form' },
        el('h1', {}, t('staff.title', {}, lang)),
        el('p', { class: 'screen-sub' }, t('staff.ownerOnly', {}, lang))
      )
    );
    return;
  }

  screen.appendChild(el('p', { class: 'screen-sub' }, t('common.loading', {}, lang)));

  let notice = null;

  async function refresh() {
    const data = await api.get(`/api/premises/${premises.id}/members`);
    draw(Array.isArray(data?.items) ? data.items : []);
  }

  function draw(members) {
    screen.textContent = '';
    screen.appendChild(el('div', { class: 'screen-head' }, el('h1', {}, t('staff.title', {}, lang))));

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

    // Invite form
    const formErr = el('div', { class: 'banner banner--error', role: 'alert', hidden: true });
    const phoneInput = el('input', {
      id: 'staff-phone',
      type: 'tel',
      inputmode: 'tel',
      maxlength: '14',
      class: 'input phone-input__field',
      placeholder: t('signin.phonePlaceholder', {}, lang),
      required: true,
    });
    const inviteBtn = el('button', { type: 'submit', class: 'btn btn-primary' }, t('staff.inviteBtn', {}, lang));

    const form = el(
      'form',
      { class: 'card app-form', novalidate: '' },
      el('h2', {}, t('staff.inviteTitle', {}, lang)),
      formErr,
      el(
        'div',
        { class: 'field' },
        el('label', { for: 'staff-phone' }, t('staff.phoneLabel', {}, lang)),
        el(
          'div',
          { class: 'phone-input' },
          el('span', { class: 'phone-input__prefix', 'aria-hidden': 'true' }, '+91'),
          phoneInput
        )
      ),
      el('div', { class: 'form-actions' }, inviteBtn)
    );

    const doInvite = oncePending(inviteBtn, async () => {
      formErr.hidden = true;
      const e164 = normalizePhone(phoneInput.value);
      if (!e164) {
        formErr.textContent = t('errors.invalidPhone', {}, lang);
        formErr.hidden = false;
        phoneInput.focus();
        return;
      }
      try {
        await api.post(`/api/premises/${premises.id}/members`, { phone: e164, role: 'staff' });
        notice = { kind: 'ok', text: t('staff.invited', {}, lang) };
        await refresh();
      } catch (err) {
        formErr.textContent = errorMessage(err, lang);
        formErr.hidden = false;
      }
    });

    form.addEventListener('submit', (e) => {
      e.preventDefault();
      doInvite();
    });
    screen.appendChild(form);

    // Members table
    const tbody = el('tbody');
    for (const m of members) {
      const displayPhone = m.phone_number || m.invited_phone || '—';
      const chipClass =
        m.status === 'active'
          ? 'status-chip status-chip--ready'
          : m.status === 'invited'
            ? 'status-chip status-chip--missing'
            : 'status-chip status-chip--neutral';

      const actionCell = el('td', { class: 'num' });
      if (m.role !== 'owner' && m.status !== 'revoked') {
        const revBtn = el('button', { type: 'button', class: 'btn btn-ghost btn-sm' }, t('staff.revoke', {}, lang));
        revBtn.addEventListener(
          'click',
          oncePending(revBtn, async () => {
            const ok = await showRevokeDialog(root, displayPhone, lang);
            if (!ok) return;
            try {
              await api.del(`/api/premises/${premises.id}/members/${m.id}`);
              notice = null;
              await refresh();
            } catch (err) {
              notice = { kind: 'error', text: errorMessage(err, lang) };
              draw(members);
            }
          })
        );
        actionCell.appendChild(revBtn);
      }

      tbody.appendChild(
        el(
          'tr',
          {},
          el('td', { class: 'tabular' }, displayPhone),
          el('td', {}, m.role),
          el('td', {}, el('span', { class: chipClass }, m.status)),
          el('td', {}, formatDate(m.created_at, lang)),
          actionCell
        )
      );
    }

    screen.appendChild(
      el(
        'section',
        { class: 'app-screen' },
        el('h2', {}, t('staff.membersTitle', {}, lang)),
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
                el('th', { scope: 'col' }, t('signin.phoneLabel', {}, lang)),
                el('th', { scope: 'col' }, 'Role'),
                el('th', { scope: 'col' }, 'Status'),
                el('th', { scope: 'col' }, 'Added'),
                el('th', { scope: 'col', class: 'num' }, '')
              )
            ),
            tbody
          )
        )
      )
    );
  }

  await refresh();
}
