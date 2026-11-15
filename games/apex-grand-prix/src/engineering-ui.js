import { engineeringProfile, COMPONENT_CATEGORIES, componentOptions } from './engineering.js';
import { componentPurchaseStatus } from './engineering-market.js';

const esc=value=>String(value).replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'})[c]);
const money=value=>`${value.toLocaleString('ru-RU')} CR`;
const GROUPS={engine:['induction','internals','cooling'],gearing:['transmission','clutch'],suspension:['dampers'],chassis:['brakeCooling']};

export function constructionLabel(spec) {
  const profile=engineeringProfile(spec),engine=profile.engine;
  return profile.electric?`${engine.motors} электромотора · ${profile.transmission.type}`
    :`${engine.name} · ${engine.displacementLitres} л · ${profile.transmission.gears} передач`;
}

export function renderEngineeringOverview(spec) {
  const profile=engineeringProfile(spec);
  const modules=[['engine','01',profile.electric?'Электропривод':'Двигатель',constructionLabel(spec)],['gearing','02','Трансмиссия',profile.transmission.type],['suspension','03','Подвеска',`${profile.suspension.front} / ${profile.suspension.rear}`],['chassis','04','Ходовая часть','Шины, тормоза, дифференциал и охлаждение']];
  return `<div class="engineering-intro"><img src="assets/cars/${spec.id}.webp" alt="${esc(spec.name)}"><div><span class="screen-kicker">ИНЖЕНЕРНАЯ КАРТА</span><h3>${esc(profile.name)}</h3><p>${esc(constructionLabel(spec))}</p><button class="btn primary" data-ws="tab" data-tab="dyno">На испытательный стенд →</button></div></div><div class="engineering-module-grid">${modules.map(([id,index,name,description])=>`<button data-ws="tab" data-tab="${id}" class="engineering-module"><span>${index}</span><h4>${esc(name)}</h4><p>${esc(description)}</p><b>Открыть агрегат →</b></button>`).join('')}</div><div class="engineering-entry-note"><div><h4>Сначала настрой. Затем проверь.</h4><p>Регулировки бесплатны. Купленные детали можно снимать и устанавливать снова. Стенд показывает работу модели под нагрузкой; практика проверяет поведение на трассе.</p></div><button class="btn ghost" data-ws="tab" data-tab="inspection">Проверить техдопуск →</button></div>`;
}

export function renderComponentCatalog(profile,spec,setup,section,locked) {
  const group=GROUPS[section]||GROUPS.chassis;
  const categories=COMPONENT_CATEGORIES.filter(item=>group.includes(item.id));
  return `<section class="component-shop"><div class="component-shop-heading"><div><p class="screen-kicker">КАТАЛОГ АГРЕГАТОВ</p><h3>Детали для ${esc(spec.name)}</h3></div><strong>${money(profile.credits)}</strong></div><p class="component-shop-note">Регулировки и установка приобретённых деталей бесплатны. Заказ оплачивается один раз; следующий уровень открывается после предыдущего. Допуск зависит от установленной конфигурации.</p>${categories.map(category=>{
    const options=componentOptions(spec,category.id);
    if(options.length<2)return '';
    return `<section class="component-category"><h4>${esc(category.name)}</h4><div class="component-options">${options.map(option=>{
      const quote=componentPurchaseStatus(profile,spec.id,category.id,option.tier),installed=(setup.components?.[category.id]||0)===option.tier;
      const owned=quote?.owned||option.tier===0;
      const label=installed?'Установлено':locked?'Закрытый парк':owned?'Установить бесплатно':quote.needsPrevious?'Нужен предыдущий уровень':quote.missingCredits?`Ещё ${money(quote.missingCredits)}`:'Заказать и установить';
      const disabled=installed||locked||(!owned&&!quote.canBuy);
      return `<article class="component-option ${installed?'installed':''}"><div class="component-tier"><span>${option.tier===0?'ЗАВОД':option.tier===1?'SPORT / 01':'RACE / 02'}</span>${installed?'<b>✓</b>':''}</div><h5>${esc(option.name)}</h5><p>${esc(option.description)}</p><strong>${option.tier===0?'Бесплатно':owned?'Приобретено':money(option.price)}</strong><button class="btn ${!owned&&quote.canBuy&&!locked?'primary':'ghost'}" data-ws="component" data-category="${category.id}" data-tier="${option.tier}" ${disabled?'disabled':''}>${esc(label)}</button></article>`;
    }).join('')}</div></section>`;
  }).join('')}</section>`;
}

export function renderChassisLinks() {
  return `<div class="engineering-chassis-links">${[['tyres','Шины и давление'],['brakes','Тормоза и баланс'],['diff','Дифференциал'],['aero','Аэродинамика']].map(([id,name])=>`<button class="btn ghost" data-ws="tab" data-tab="${id}">${name} →</button>`).join('')}</div>`;
}
