import { Menu, loadSettings } from './menu.js';

const menu = new Menu(loadSettings());
window.apex = menu;

window.addEventListener('error', (e) => menu.showError(e.error || e.message));
window.addEventListener('unhandledrejection', (e) => menu.showError(e.reason));

menu.boot().catch((err) => menu.showError(err));

const commandSearch = document.getElementById('find-command');
commandSearch.addEventListener('input', () => {
  const query = commandSearch.value.trim().toLocaleLowerCase('ru');
  let matches = 0;
  for (const card of document.querySelectorAll('#screen-controls .keys-card')) {
    const rows = [...card.querySelectorAll('tr')];
    if (!rows.length) { card.hidden = !!query; continue; }
    for (const row of rows) {
      row.hidden = !(row.textContent+' '+(row.dataset.search??'')).toLocaleLowerCase('ru').includes(query);
      if (!row.hidden) matches++;
    }
    card.hidden = rows.every(row => row.hidden);
  }
  document.getElementById('commands-empty').hidden = matches > 0;
});
