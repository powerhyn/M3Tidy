// 플로팅 창 시안 — 체크, 완료됨 접기, 추가, 받은편지함 처리, 창 접기.
(function () {
  'use strict';

  var state = {
    collapsed: false,
    showDone: true,
    tasks: [
      { text: '분기 보고서 초안 작성', carry: 3, done: false },
      { text: '세탁소에서 코트 찾기', carry: 1, done: false },
      { text: '운동 30분', carry: 0, done: false },
      { text: '은행 앱으로 자동이체 변경', carry: 0, done: false },
      { text: '우유 사기', carry: 0, done: true },
      { text: '엄마한테 전화', carry: 0, done: true }
    ],
    inbox: ['택배 반품 신청']
  };

  var root = document.getElementById('float');
  function esc(s) {
    return String(s).replace(/[&<>"']/g, function (c) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c];
    });
  }
  var BADGE = '<span class="app-badge"><svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="#fff" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M4 7l2 2 3.5-3.5"/><path d="M13 7h7"/><path d="M4 16l2 2 3.5-3.5"/><path d="M13 16h7"/></svg></span>';
  var UP = '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M6 15l6-6 6 6"/></svg>';
  var DOWN = '<svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M6 9l6 6 6-6"/></svg>';
  var INBOX = '<svg width="13" height="13" viewBox="0 0 24 24" fill="none" stroke="var(--inbox-strong)" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M22 12h-6l-2 3h-4l-2-3H2"/><path d="M5.5 5.1 2 12v6a2 2 0 0 0 2 2h16a2 2 0 0 0 2-2v-6l-3.5-6.9A2 2 0 0 0 16.8 4H7.2a2 2 0 0 0-1.7 1.1z"/></svg>';

  function taskHTML(t, i, compact) {
    var red = t.carry >= 3 && !t.done;
    var size = compact ? ' sm' : '';
    var circle = t.done
      ? '<button type="button" class="circle' + size + ' filled k-done" data-action="toggle" data-i="' + i + '" aria-label="완료 취소">✓</button>'
      : '<button type="button" class="circle' + size + (red ? ' red' : '') + '" data-action="toggle" data-i="' + i + '" aria-label="완료 표시"></button>';
    var chip = t.carry > 0 ? '<span class="chip' + (red ? ' red' : '') + '">↻' + t.carry + '</span>' : '';
    return '<div class="task' + (compact ? ' compact' : '') + (t.done ? ' done' : '') + (red ? ' red' : '') + '">' + circle + '<span class="t">' + esc(t.text) + '</span>' + chip + '</div>';
  }

  /** 접힌 창: 머리줄 + 남은 할 일 최대 3개. */
  var COMPACT_COUNT = 3;
  function compactHTML() {
    var openIdx = [];
    state.tasks.forEach(function (t, i) { if (!t.done) openIdx.push(i); });
    var shown = openIdx.slice(0, COMPACT_COUNT);
    var more = openIdx.length - shown.length;

    var html = '<div class="collapsed-bar">' + BADGE + '<b>남은 ' + openIdx.length + '</b>' +
      (state.inbox.length ? '<span class="chip teal">받은편지함 ' + state.inbox.length + '</span>' : '') +
      '<span class="spacer"></span><button type="button" class="icon-btn" data-action="collapse" aria-label="펼치기">' + DOWN + '</button></div>';
    html += '<div class="compact-body">';
    if (!openIdx.length) html += '<div class="all-done">모두 끝냈어요!</div>';
    html += shown.map(function (i) { return taskHTML(state.tasks[i], i, true); }).join('');
    if (more > 0) html += '<button type="button" class="more" data-action="collapse">+' + more + '개 더 보기</button>';
    html += '</div>';
    return html;
  }

  function render() {
    var open = [], done = [];
    state.tasks.forEach(function (t, i) { (t.done ? done : open).push(taskHTML(t, i, false)); });
    root.className = 'float' + (state.collapsed ? ' collapsed' : '');

    if (state.collapsed) {
      root.innerHTML = compactHTML();
      return;
    }

    var html = '<div class="float-head"><div class="float-title">' + BADGE +
      '<div class="spacer"><div class="name">오늘</div><div class="sub">11월 30일 (월)</div></div>' +
      '<button type="button" class="icon-btn" data-action="collapse" aria-label="접기">' + UP + '</button></div>' +
      '<div class="mini-stats">' +
      '<div><b class="c-red">' + open.length + '</b><span>남음</span></div>' +
      '<div><b class="c-green">' + done.length + '</b><span>완료</span></div>' +
      '<div><b class="' + (state.inbox.length ? 'c-teal' : 'c-dim') + '">' + state.inbox.length + '</b><span>받은편지함</span></div>' +
      '</div></div>';

    html += '<div class="float-body">' +
      '<label class="add-field"><span class="plus" aria-hidden="true">+</span><span class="sr-only">할 일 추가</span><input id="float-add" placeholder="할 일 추가"></label>';
    if (!open.length && done.length) html += '<div class="all-done">모두 끝냈어요!</div>';
    html += open.join('');
    if (done.length) {
      html += '<button type="button" class="fold" data-action="fold">완료됨 ' + done.length + ' ' + (state.showDone ? '▾' : '▸') + '</button>';
      if (state.showDone) html += done.join('');
    }
    if (state.inbox.length) {
      html += '<div class="fold" style="cursor:default">' + INBOX + ' 받은편지함 ' + state.inbox.length + '</div>';
      html += state.inbox.map(function (text, i) {
        return '<div class="card inbox-card"><div class="row"><span class="circle sm inbox" aria-hidden="true"></span>' + esc(text) + '</div>' +
          '<div class="acts"><button type="button" class="btn btn-primary btn-sm" data-action="inbox-add" data-i="' + i + '">오늘에 추가</button>' +
          '<button type="button" class="btn btn-sm" data-action="inbox-done" data-i="' + i + '">완료</button>' +
          '<span class="spacer"></span><button type="button" class="btn btn-ghost btn-sm" data-action="inbox-delete" data-i="' + i + '">삭제</button></div></div>';
      }).join('');
    }
    html += '</div>';
    root.innerHTML = html;
  }

  function addTask(text) {
    text = text.trim();
    if (!text) return false;
    state.tasks.push({ text: text, carry: 0, done: false });
    render();
    return true;
  }

  document.addEventListener('click', function (e) {
    var el = e.target.closest('[data-action]');
    if (!el) return;
    var i = Number(el.dataset.i);
    switch (el.dataset.action) {
      case 'toggle': state.tasks[i].done = !state.tasks[i].done; break;
      case 'fold': state.showDone = !state.showDone; break;
      case 'collapse': state.collapsed = !state.collapsed; break;
      case 'inbox-add': state.tasks.push({ text: state.inbox[i], carry: 0, done: false }); state.inbox.splice(i, 1); break;
      case 'inbox-done': state.tasks.push({ text: state.inbox[i], carry: 0, done: true }); state.inbox.splice(i, 1); break;
      case 'inbox-delete': state.inbox.splice(i, 1); break;
      default: return;
    }
    render();
  });

  document.addEventListener('keydown', function (e) {
    if (e.isComposing) return;
    if (e.key === 'Enter' && e.target.id === 'float-add') {
      if (addTask(e.target.value)) document.getElementById('float-add').focus();
    } else if (e.target.id === 'quick') {
      if (e.key === 'Enter' && addTask(e.target.value)) {
        e.target.value = '';
        flash('오늘 목록에 추가했어요');
      } else if (e.key === 'Escape') {
        e.target.value = '';
        e.target.blur();
        flash('닫혔어요 (실제 앱에서는 창이 사라져요)');
      }
    }
  });

  var timer;
  function flash(text) {
    var el = document.getElementById('flash');
    el.textContent = text;
    clearTimeout(timer);
    timer = setTimeout(function () { el.textContent = ''; }, 1800);
  }

  render();
})();
