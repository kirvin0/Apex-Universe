import { CAR_CATALOG, carPurchaseStatus, LEAGUES } from './career.js';
import { specById } from './cars.js';
import { formatLapTime } from './utils.js';
import { SPONSORS, PROGRAM_VENUES, VENUE_MEDALS, CAREER_MILESTONES, sponsorProgress, venueProgress, milestoneProgress } from './career-programs.js';

const esc = value => String(value).replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'})[c]);
const num = value => Math.round(value).toLocaleString('ru-RU');
const reward = item => `+${num(item.credits)} CR <span>· +${num(item.xp)} XP</span>`;
const labels = {finishes:'Финиши',clean:'Чистые заезды',podiums:'Подиумы',tracks:'Разные трассы',cars:'Разные машины'};
const steps = items => `<ul class="program-steps">${items.map(s=>`<li class="${s.done?'done':''}"><span>${labels[s.key]}</span><b>${Math.min(s.current,s.target)} / ${s.target}</b><progress value="${Math.min(s.current,s.target)}" max="${s.target}" aria-label="${labels[s.key]}: ${Math.min(s.current,s.target)} из ${s.target}"></progress></li>`).join('')}</ul>`;

export function carGoal(profile) {
  const target=CAR_CATALOG.find(c=>c.id===profile.programs?.targetCarId&&!profile.ownedCars.includes(c.id))
    ||CAR_CATALOG.find(c=>!profile.ownedCars.includes(c.id));
  return target ? {...carPurchaseStatus(profile,target.id),id:target.id,name:specById(target.id).name} : null;
}

export function renderNextGoal(profile) {
  const goal=carGoal(profile);
  if(!goal){
    const sponsor=sponsorProgress(profile);
    return `<div class="goal-copy"><span class="program-eyebrow">ГАРАЖ СОБРАН</span><h3>${esc(sponsor.name)}</h3><p>${sponsor.state.finished?'Программа выполнена. Можно подписать следующий контракт.':'Продолжай программу спонсора и улучшай мастерство трасс.'}</p></div><button class="btn ghost" data-action="program-contracts">К программам →</button>`;
  }
  const ready=goal.canBuy;
  return `<div class="goal-copy"><span class="program-eyebrow">${ready?'МОЖНО ПОКУПАТЬ':'МОЯ СЛЕДУЮЩАЯ МАШИНА'}</span><h3>${esc(goal.name)}</h3><p>${ready?'Деньги и уровень готовы. Покупку подтверждаешь ты.':'Кредиты и опыт растут после заездов. Цель можно сменить в автосалоне.'}</p></div>
    <div class="goal-meters"><label><span>Бюджет <b>${num(Math.min(profile.credits,goal.price))} / ${num(goal.price)} CR</b></span><progress value="${Math.min(profile.credits,goal.price)}" max="${goal.price}"></progress></label><label><span>Допуск <b>${goal.missingXp?`ещё ${num(goal.missingXp)} XP`:`ур. ${goal.level} · готово`}</b></span><progress value="${Math.min(profile.xp,profile.xp+goal.missingXp)}" max="${Math.max(1,profile.xp+goal.missingXp)}"></progress></label></div>
    <button class="btn ${ready?'primary':'ghost'}" data-action="program-car-market" data-car="${goal.id}">${ready?'К покупке':'Посмотреть машину'} →</button>`;
}

export function renderSponsors(profile) {
  return SPONSORS.map(s=>{
    const p=sponsorProgress(profile,s.id),active=profile.programs.activeSponsor===s.id;
    return `<article class="sponsor-card ${active?'active':''}"><div class="program-card-top"><span class="program-eyebrow">${p.state.finished?'ВЫПОЛНЕНА':active?'ТВОЙ СПОНСОР':'ПРОГРАММА СПОНСОРА'}</span><span class="sponsor-number">0${SPONSORS.indexOf(s)+1}</span></div><h4>${esc(s.name)}</h4><p>${esc(s.description)}</p>${steps(p.steps)}<div class="program-card-footer"><strong>${reward(p)}</strong><button class="btn ${active&&!p.state.finished?'ghost':'primary'}" data-action="${p.state.finished?'sponsor-renew':'sponsor-select'}" data-sponsor="${s.id}" ${active&&!p.state.finished?'disabled':''}>${p.state.finished?'Следующий контракт':active?'Выбрана':'Выбрать'}</button></div></article>`;
  }).join('');
}

export function renderVenues(profile) {
  return PROGRAM_VENUES.map(v=>{
    const p=venueProgress(profile,v.id);
    return `<article class="venue-program"><div class="venue-program-art" style="background-image:url(assets/venues/${v.id}.webp)"><span>${esc(v.theme)}</span><h4>${esc(v.name)}</h4></div><div class="venue-program-body"><div class="venue-medals" aria-label="Медали трассы">${VENUE_MEDALS.map((m,i)=>`<span class="${p.state.claimed.includes(m.id)?'earned':''}" title="${esc(m.name)}">${['Бронза','Серебро','Золото'][i]} ${p.state.claimed.includes(m.id)?'✓':''}</span>`).join('')}</div><h5>${p.next?esc(p.next.name):'Маршрут освоен'}</h5>${p.next?steps(p.steps):'<p>Все три награды получены. Впереди — личные рекорды на других машинах.</p>'}${p.next?`<strong class="program-reward">${reward(p.next)}</strong>`:''}<details class="program-rules"><summary>Все ступени мастерства</summary>${VENUE_MEDALS.map(m=>`<p><b>${esc(m.name)}</b> · ${Object.entries(m.goals).map(([k,n])=>`${labels[k]}: ${n}`).join(', ')}<br>${reward(m)}</p>`).join('')}</details><button class="btn ghost" data-action="program-track" data-track="${v.id}">Подготовить заезд →</button></div></article>`;
  }).join('');
}

export function renderMilestones(profile) {
  const claimed=profile.programs.claimedMilestones;
  const row=m=>{
    const p=milestoneProgress(profile,m),done=claimed.includes(m.id);
    const requirement=m.league?`Достигнуть лиги ${LEAGUES.find(l=>l.id===m.league)?.name}`:`${labels[m.stat]}: ${Math.min(p.current,p.target)} / ${p.target}`;
    return `<li class="milestone-row ${done?'complete':''}"><span class="milestone-check" aria-hidden="true">${done?'✓':'○'}</span><div><b>${esc(m.name)}</b><small>${esc(requirement)}</small></div><strong>${done?'Получено':reward(m)}</strong></li>`;
  };
  const upcoming=CAREER_MILESTONES.filter(m=>!claimed.includes(m.id)).slice(0,3);
  return `<div class="milestone-heading"><div><span class="program-eyebrow">ДОЛГАЯ ДИСТАНЦИЯ</span><h3>Вехи карьеры</h3></div><b>${claimed.length} / ${CAREER_MILESTONES.length}</b></div>${upcoming.length?`<ul class="milestone-list">${upcoming.map(row).join('')}</ul>`:'<p>Все вехи достигнуты. Продолжай программы спонсоров и покоряй трассы.</p>'}<details class="program-rules"><summary>Все вехи и награды</summary><ul class="milestone-list">${CAREER_MILESTONES.map(row).join('')}</ul></details>`;
}

export function renderTrackRecords(profile) {
  const rows=PROGRAM_VENUES.flatMap(v=>Object.entries(profile.programs.venues[v.id].records).flatMap(([id,r])=>{
    const time=v.id==='drag-strip'?r.bestDragMs:r.bestLapMs;
    return time?[`<tr><td>${esc(v.name)}</td><td>${esc(specById(id).name)}</td><td>${formatLapTime(time)}</td></tr>`]:[];
  }));
  return `<p class="screen-kicker">ХРОНОМЕТРАЖ</p><h3>Личные рекорды</h3>${rows.length?`<div class="ws-table-wrap"><table><thead><tr><th>Трасса</th><th>Машина</th><th>Лучшее время</th></tr></thead><tbody>${rows.join('')}</tbody></table></div>`:'<p class="apex-empty">Заверши заезд: здесь появятся лучшие круги и время драга для каждой трассы и машины.</p>'}<p class="program-note">Старые рекорды без указания трассы сохранены в статистике машины. Новые записываются отдельно по маршрутам.</p>`;
}
