import { Menu, loadSettings } from './menu.js';

const menu = new Menu(loadSettings());
window.apex = menu;

window.addEventListener('error', (e) => menu.showError(e.error || e.message));
window.addEventListener('unhandledrejection', (e) => menu.showError(e.reason));

menu.boot().catch((err) => menu.showError(err));
