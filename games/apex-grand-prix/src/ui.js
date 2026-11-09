const byId = id => document.getElementById(id);

export function setSelection(container, attribute, value) {
  for (const control of container?.querySelectorAll('[data-' + attribute + ']') ?? []) {
    control.setAttribute('aria-pressed', String(control.dataset[attribute] === value));
  }
}

export function notify(message, type = 'info', durationMs) {
  const stack = byId('apex-notices');
  if (!stack) return;
  const last = stack.lastElementChild;
  if (last?.dataset.message === message && last.dataset.type === type) return;
  const notice = document.createElement('div');
  notice.className = 'apex-notice';
  notice.dataset.type = type;
  notice.dataset.message = message;
  notice.setAttribute('role', type === 'error' || type === 'warn' ? 'alert' : 'status');
  const mark = document.createElement('span');
  mark.className = 'apex-notice-mark';
  mark.setAttribute('aria-hidden', 'true');
  mark.textContent = ({ success: '✓', error: '×', warn: '!', info: 'i' })[type] || 'i';
  const copy = document.createElement('span');
  copy.className = 'apex-notice-copy';
  copy.textContent = message;
  notice.append(mark, copy);
  stack.append(notice);
  while (stack.childElementCount > 3) stack.firstElementChild.remove();
  const fallback = type === 'error' || type === 'warn' ? 6500 : 3600;
  const timeout = Number.isFinite(Number(durationMs)) ? Math.max(1800, Number(durationMs)) : fallback;
  window.setTimeout(() => notice.remove(), timeout);
}

export function showBlockingNotice({ title, message, details = [], accept = 'Понятно', tone = 'warning' }) {
  byId('apex-blocking-notice')?.remove();
  const dialog = document.createElement('dialog');
  dialog.id = 'apex-blocking-notice';
  dialog.className = `apex-dialog apex-blocking-notice ${tone}`;
  dialog.setAttribute('role', 'alertdialog');
  dialog.setAttribute('aria-modal', 'true');
  dialog.setAttribute('aria-labelledby', 'apex-blocking-title');
  dialog.setAttribute('aria-describedby', 'apex-blocking-message');

  const mark = document.createElement('div');
  mark.className = 'apex-blocking-mark';
  mark.setAttribute('aria-hidden', 'true');
  mark.textContent = tone === 'error' ? '×' : '!';
  const eyebrow = document.createElement('span');
  eyebrow.className = 'apex-blocking-eyebrow';
  eyebrow.textContent = tone === 'error' ? 'ДЕЙСТВИЕ ОСТАНОВЛЕНО' : 'НУЖНО ДРУГОЕ ДЕЙСТВИЕ';
  const heading = Object.assign(document.createElement('h2'), { id: 'apex-blocking-title', textContent: title });
  const description = Object.assign(document.createElement('p'), { id: 'apex-blocking-message', textContent: message });
  const content = document.createElement('div');
  content.className = 'apex-blocking-content';
  content.append(mark, eyebrow, heading, description);
  if (details.length) {
    const list = document.createElement('ul');
    list.className = 'apex-blocking-details';
    for (const detail of details) {
      const item = document.createElement('li');
      item.textContent = detail;
      list.append(item);
    }
    content.append(list);
  }
  const actions = document.createElement('div');
  actions.className = 'apex-dialog-actions';
  const close = Object.assign(document.createElement('button'), {
    className: 'btn primary', type: 'button', textContent: accept, autofocus: true,
  });
  close.addEventListener('click', () => dialog.close());
  actions.append(close);
  dialog.append(content, actions);
  document.body.append(dialog);
  dialog.addEventListener('close', () => dialog.remove(), { once: true });
  dialog.addEventListener('cancel', () => dialog.remove(), { once: true });
  dialog.showModal();
  close.focus({ preventScroll: true });
  return dialog;
}

export function confirmAction({ title, message, accept, cancel: cancelText = 'Отмена', danger = false }) {
  if (byId('apex-confirm')) return Promise.resolve(false);
  const dialog = document.createElement('dialog');
  dialog.id = 'apex-confirm';
  dialog.className = 'apex-dialog';
  dialog.dataset.kind = danger ? 'danger' : 'confirm';
  dialog.setAttribute('aria-labelledby', 'apex-confirm-title');
  dialog.setAttribute('aria-describedby', 'apex-confirm-message');
  const form = document.createElement('form');
  form.method = 'dialog';
  const heading = Object.assign(document.createElement('h2'), { id: 'apex-confirm-title' });
  const icon = document.createElement('span');
  icon.className = 'apex-dialog-icon';
  icon.setAttribute('aria-hidden', 'true');
  icon.textContent = danger ? '!' : '?';
  heading.append(icon, document.createTextNode(title));
  const description = Object.assign(document.createElement('p'), { id: 'apex-confirm-message', textContent: message });
  const actions = document.createElement('div');
  actions.className = 'apex-dialog-actions';
  const cancel = Object.assign(document.createElement('button'), { className: 'btn ghost', value: 'cancel', textContent: cancelText, autofocus: true });
  const ok = Object.assign(document.createElement('button'), { className: 'btn ' + (danger ? 'apex-danger' : 'primary'), value: 'accept', textContent: accept });
  actions.append(cancel, ok);
  form.append(heading, description, actions);
  dialog.append(form);
  document.body.append(dialog);
  return new Promise(resolve => {
    dialog.addEventListener('close', () => {
      const accepted = dialog.returnValue === 'accept';
      dialog.remove();
      resolve(accepted);
    }, { once: true });
    dialog.showModal();
  });
}
