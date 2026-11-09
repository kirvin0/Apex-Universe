const byId = id => document.getElementById(id);

export function setSelection(container, attribute, value) {
  for (const control of container?.querySelectorAll('[data-' + attribute + ']') ?? []) {
    control.setAttribute('aria-pressed', String(control.dataset[attribute] === value));
  }
}

export function notify(message, type = 'info') {
  const stack = byId('apex-notices');
  if (!stack) return;
  const last = stack.lastElementChild;
  if (last?.textContent === message && last.dataset.type === type) return;
  const notice = document.createElement('p');
  notice.className = 'apex-notice';
  notice.dataset.type = type;
  notice.textContent = message;
  stack.append(notice);
  while (stack.childElementCount > 3) stack.firstElementChild.remove();
  window.setTimeout(() => notice.remove(), type === 'error' ? 6500 : 3600);
}

export function confirmAction({ title, message, accept, cancel: cancelText = 'Отмена', danger = false }) {
  if (byId('apex-confirm')) return Promise.resolve(false);
  const dialog = document.createElement('dialog');
  dialog.id = 'apex-confirm';
  dialog.className = 'apex-dialog';
  dialog.setAttribute('aria-labelledby', 'apex-confirm-title');
  dialog.setAttribute('aria-describedby', 'apex-confirm-message');
  const form = document.createElement('form');
  form.method = 'dialog';
  const heading = Object.assign(document.createElement('h2'), { id: 'apex-confirm-title', textContent: title });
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
