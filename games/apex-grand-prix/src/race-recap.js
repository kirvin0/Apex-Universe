import { sampleProgression } from './progression.js';

const number = (value) => Math.round(value).toLocaleString('ru-RU');
const escape = (value) => String(value).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' })[c]);

export function renderRaceRecap(model, reward, detailHtml) {
  const promoted = model.level > model.previousLevel;
  const fromLeague = model.before.leagues[model.before.leagueId];
  const ratingNote = model.ratingGained > 0 ? `Рейтинг ${model.league.name}`
    : model.ratingReason === 'free-race' ? 'Свободный заезд · без рейтинга'
    : model.ratingReason === 'goal-not-met' ? 'Цель этапа не выполнена'
    : 'Лучший результат уже учтён';
  const milestones = [
    model.promotion ? `<div class="recap-milestone league"><span class="recap-emblem" aria-hidden="true">↗</span><div><span>НОВАЯ ЛИГА</span><strong>${escape(fromLeague.name)} <i>→</i> ${escape(model.currentLeague.name)}</strong><p>Открыты новые чемпионаты</p></div></div>` : '',
    promoted ? `<div class="recap-milestone level"><span class="recap-emblem" aria-hidden="true">${model.level}</span><div><span>ПОВЫШЕНИЕ ПИЛОТА</span><strong>Уровень ${model.previousLevel} <i>→</i> ${model.level}</strong><p>Новый шаг в карьере</p></div></div>` : '',
    reward.newPersonalBest || reward.newDragRecord ? '<div class="recap-record"><span aria-hidden="true">◆</span> Новый личный рекорд</div>' : '',
    reward.programAwards?.length ? `<div class="recap-record recap-program"><span aria-hidden="true">✓</span><div><b>${escape(reward.programAwards[0].title)}${reward.programAwards.length>1?` · ещё ${reward.programAwards.length-1}`:''}</b><small>Цели выполнены · +${number(reward.programAwards.reduce((sum,a)=>sum+a.credits,0))} CR · +${number(reward.programAwards.reduce((sum,a)=>sum+a.xp,0))} XP</small></div></div>` : '',
  ].filter(Boolean).join('');
  return `<div class="recap-heading"><span>ПРОГРЕСС ЗА ЗАЕЗД</span><span>${escape(model.currentLeague.name)} <i>ЛИГА</i></span></div>
    <div class="recap-stats">
      <div class="recap-stat"><span>Кредиты</span><strong aria-label="Начислено ${model.creditsGained} кредитов">+<b data-recap="credits" aria-hidden="true">${number(model.creditsGained)}</b><small>CR</small></strong></div>
      <div class="recap-stat"><span>Опыт пилота</span><strong aria-label="Начислено ${model.xpGained} опыта">+<b data-recap="xp" aria-hidden="true">${number(model.xpGained)}</b><small>XP</small></strong></div>
      <div class="recap-stat"><span>Рейтинг лиги</span><strong aria-label="Начислено ${model.ratingGained} рейтинга">+<b data-recap="rating-gain" aria-hidden="true">${number(model.ratingGained)}</b><small>РТГ</small></strong></div>
    </div>
    <div class="recap-body ${milestones ? 'has-milestones' : ''}"><div class="recap-progress"><div class="recap-progress-head"><span class="recap-level-badge" data-recap="level">${model.level}</span><div><span>УРОВЕНЬ ПИЛОТА</span><strong data-recap="level-label">Уровень ${model.level}</strong></div><small data-recap="remaining"></small></div>
      <div class="recap-track" aria-hidden="true"><i data-recap="xp-bar"></i></div>
      <div class="recap-league-head"><span>${escape(ratingNote)}</span><strong><b data-recap="rating">${number(model.ratingAfter)}</b>${model.league.goal ? ` / ${model.league.goal}` : ''}</strong></div>
      <div class="recap-track league-track" aria-hidden="true"><i data-recap="rating-bar"></i></div>
      ${model.league.id !== model.currentLeague.id ? `<p class="recap-league-note">Результат в ${escape(model.league.name)} · текущая лига ${escape(model.currentLeague.name)}</p>` : ''}
    </div>
    ${milestones ? `<div class="recap-milestones">${milestones}</div>` : ''}
    </div>
    <details class="recap-details"><summary>Подробнее о награде и повышении</summary>${detailHtml}</details>
    <button type="button" class="recap-career-link" data-action="career">Продолжить карьеру <span aria-hidden="true">→</span></button>`;
}

export function presentRaceRecap(box, model, motion, animate) {
  const nodes = Object.fromEntries([...box.querySelectorAll('[data-recap]')].map((node) => [node.dataset.recap, node]));
  const draw = (t) => {
    const frame = sampleProgression(model, t);
    const put = (key, value) => { if (nodes[key]) nodes[key].textContent = value; };
    put('credits', number(frame.creditsGained)); put('xp', number(frame.xpGained));
    put('rating-gain', number(frame.ratingGained)); put('rating', number(frame.rating));
    put('level', frame.rank.level); put('level-label', `Уровень ${frame.rank.level}`);
    put('remaining', frame.maxLevel ? 'Максимальный уровень' : `${number(Math.max(0, frame.rank.next - frame.xp))} XP до ур. ${frame.rank.level + 1}`);
    if (nodes['xp-bar']) nodes['xp-bar'].style.transform = `scaleX(${frame.maxLevel ? 1 : frame.rank.progress})`;
    if (nodes['rating-bar']) nodes['rating-bar'].style.transform = `scaleX(${model.league.goal ? Math.min(1, frame.rating / model.league.goal) : 1})`;
    box.dataset.counting = String(t < 1);
    box.dataset.levelUp = String(frame.rank.level > model.previousLevel);
  };
  motion.tween.play(draw, { immediate: !animate || motion.reduced });
  if (animate) box.querySelectorAll('.recap-milestone,.recap-record').forEach((element, i) => motion.reveal(element, i, true));
}
