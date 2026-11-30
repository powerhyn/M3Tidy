// 아침 정리 A안 — 눌러 볼 수 있는 시안. 앱의 정리 규칙(BulletCore)을 흉내 낸다.
(function () {
  'use strict';

  var ITEMS = [
    { id: 0, text: '분기 보고서 초안 작성', carry: 2, group: 'carried' },
    { id: 1, text: '오래 묵은 블로그 글 정리', carry: 4, group: 'carried' },
    { id: 2, text: '세탁소에서 코트 찾기', carry: 0, group: 'carried' },
    { id: 3, text: '종합소득세 서류 준비', carry: 1, group: 'scheduled', due: '11/29 (일)' },
    { id: 4, text: '우유 사기', carry: 0, group: 'inbox' },
    { id: 5, text: '엄마한테 전화', carry: 0, group: 'inbox' }
  ];
  var GROUPS = [
    { key: 'carried', title: '못 끝낸 일 · 11/29 (일)', short: '못 끝낸 일' },
    { key: 'scheduled', title: '예정된 일', short: '예정된 일' },
    { key: 'inbox', title: '받은편지함', short: '받은편지함' }
  ];
  var THRESHOLD = 0.8;
  var OVER = 3;
  var GLYPH = { migrate: '→', postpone: '↷', split: '⇉', drop: '✕', add: '+', done: '✓' };

  var state;
  function reset() {
    state = {
      decisions: {}, mode: 'overview', modeId: null,
      typed: '', passed: {}, pasteBlocked: false,
      day: 1, parts: ['', ''], newItems: ['운동 30분'], overlay: null
    };
  }
  reset();

  var $ = function (id) { return document.getElementById(id); };
  function esc(s) {
    return String(s).replace(/[&<>"']/g, function (c) {
      return { '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c];
    });
  }

  // ---------- 유사도 (앱과 같은 규칙: 띄어쓰기·문장부호 무시, 한글은 자모 단위) ----------
  function norm(s) {
    return Array.from(s.toLowerCase().normalize('NFD').replace(/[\s\p{P}\p{S}]/gu, ''));
  }
  function ratio(a, b) {
    var x = norm(a), y = norm(b), n = Math.max(x.length, y.length);
    if (!n) return 1;
    var prev = [];
    for (var j = 0; j <= y.length; j++) prev[j] = j;
    for (var i = 1; i <= x.length; i++) {
      var cur = [i];
      for (j = 1; j <= y.length; j++) {
        cur[j] = Math.min(prev[j] + 1, cur[j - 1] + 1, prev[j - 1] + (x[i - 1] === y[j - 1] ? 0 : 1));
      }
      prev = cur;
    }
    return 1 - prev[y.length] / n;
  }

  // ---------- 상태 바꾸기 ----------
  function item(id) { return ITEMS.filter(function (i) { return i.id === id; })[0]; }
  function decidedCount() { return Object.keys(state.decisions).length; }
  function leftCount() { return ITEMS.length - decidedCount(); }

  function setMode(mode, id) {
    state.mode = mode; state.modeId = id;
    state.typed = ''; state.pasteBlocked = false; state.day = 1; state.parts = ['', ''];
    render();
    var focus = mode === 'migrate' ? $('retype') : (mode === 'split' ? document.querySelector('[data-part="0"]') : null);
    if (focus) focus.focus();
  }

  function decide(id, d) {
    state.decisions[id] = d;
    state.mode = 'overview'; state.modeId = null;
    render();
  }

  function dayLabel(day) {
    var w = ['일', '월', '화', '수', '목', '금', '토'][(day + 1) % 7];  // 2026-12-01은 화요일
    return '12월 ' + day + '일 (' + w + ')';
  }

  function todayList() {
    var list = [];
    ITEMS.forEach(function (it) {
      var d = state.decisions[it.id];
      if (d) d.today.forEach(function (t) { list.push({ text: t.text, done: t.done, carry: t.carry, note: '' }); });
    });
    state.newItems.forEach(function (text, i) {
      list.push({ text: text, done: false, carry: 0, note: '새로 추가', removeIndex: i });
    });
    return list;
  }

  // ---------- 그리기 ----------
  function renderProgress() {
    var done = decidedCount(), total = ITEMS.length, left = leftCount();
    var dash = (163.4 * done / total).toFixed(1) + ' 163.4';
    $('progress').innerHTML =
      '<div class="ring"><svg width="60" height="60" viewBox="0 0 60 60" aria-hidden="true">' +
      '<circle class="track" cx="30" cy="30" r="26" fill="none" stroke-width="6"/>' +
      '<circle class="bar" cx="30" cy="30" r="26" fill="none" stroke-width="6" stroke-linecap="round" stroke-dasharray="' + dash + '" transform="rotate(-90 30 30)"' + (done ? '' : ' opacity="0"') + '/>' +
      '</svg><span>' + done + '/' + total + '</span></div>' +
      '<div><div style="font-size:14px;font-weight:600">' + (left ? '정리 중' : '정리 완료') + '</div>' +
      '<div class="small muted">' + (left ? '남은 항목 ' + left + '개' : '오늘을 시작할 수 있어요') + '</div></div>';
  }

  function renderGroups() {
    $('groups').innerHTML = GROUPS.map(function (g) {
      var list = ITEMS.filter(function (i) { return i.group === g.key; });
      var left = list.filter(function (i) { return !state.decisions[i.id]; }).length;
      return '<a href="#sec-' + g.key + '"><span class="dot ' + g.key + '"></span><span class="spacer">' + g.short + '</span>' +
        '<span class="count' + (left ? '' : ' done') + '">' + (left ? left : '✓') + '</span></a>';
    }).join('');
  }

  function renderStats() {
    var over = ITEMS.filter(function (i) { return i.carry >= OVER; }).length;
    $('stats').innerHTML =
      '<div><b>' + ITEMS.length + '</b><span>정리할 항목</span></div>' +
      '<div><b>' + leftCount() + '</b><span>남은 항목</span></div>' +
      '<div><b class="' + (over ? '' : 'dim') + '">' + over + '</b><span>3번 넘게 옮긴 일</span></div>' +
      '<div><b class="green">' + todayList().length + '</b><span>오늘 할 일</span></div>';
  }

  function itemHTML(it) {
    var d = state.decisions[it.id];
    var over = it.carry >= OVER;
    var red = over && !d;
    var active = state.mode !== 'overview' && state.modeId === it.id;
    var inbox = it.group === 'inbox';
    var cls = 'item' + (red ? ' is-red' : '') + (active ? ' is-active' : '') + (d ? ' is-decided' : '') + (d && d.kind === 'drop' ? ' is-dropped' : '');

    var circle = d
      ? '<span class="circle filled k-' + d.kind + '" aria-hidden="true">' + GLYPH[d.kind] + '</span>'
      : '<span class="circle ' + (red ? 'red' : it.group) + '" aria-hidden="true"></span>';

    var meta = '';
    if (it.carry > 0) meta += '<span class="chip' + (over ? ' red' : '') + '">↻ ' + it.carry + '번 옮김</span>';
    if (it.due) meta += '<span class="chip purple">예정 ' + it.due + '</span>';
    if (red) meta += '<span class="warn">쪼개거나, 지우거나, 날짜를 정해 보세요</span>';
    if (d) meta += '<span>' + esc(d.label) + '</span>';

    var actions;
    if (d) {
      actions = '<button type="button" class="btn btn-ghost" data-action="undo" data-id="' + it.id + '">되돌리기</button>';
    } else if (inbox) {
      actions = '<button type="button" class="btn btn-primary" data-action="add" data-id="' + it.id + '">오늘에 추가</button>' +
        '<button type="button" class="btn" data-action="done" data-id="' + it.id + '">완료</button>' +
        '<button type="button" class="btn btn-ghost" data-action="drop" data-id="' + it.id + '">삭제</button>';
    } else {
      actions = '<button type="button" class="btn btn-primary" data-action="migrate" data-id="' + it.id + '">오늘로 옮기기</button>' +
        '<button type="button" class="btn" data-action="postpone" data-id="' + it.id + '">미루기</button>' +
        '<button type="button" class="btn" data-action="split" data-id="' + it.id + '">쪼개기</button>' +
        '<button type="button" class="btn btn-ghost" data-action="drop" data-id="' + it.id + '">지우기</button>';
    }

    return '<div class="' + cls + '">' + circle +
      '<div class="body"><span class="text">' + esc(it.text) + '</span>' +
      (meta ? '<div class="meta">' + meta + '</div>' : '') + '</div>' +
      '<div class="actions">' + actions + '</div></div>';
  }

  function renderList() {
    $('list').innerHTML = GROUPS.map(function (g) {
      var list = ITEMS.filter(function (i) { return i.group === g.key; });
      if (!list.length) return '';
      return '<section class="section" id="sec-' + g.key + '">' +
        '<h2><span class="dot ' + g.key + '"></span>' + g.title + '<span class="n">' + list.length + '</span></h2>' +
        list.map(itemHTML).join('') + '</section>';
    }).join('');
  }

  function renderFooter() {
    var left = leftCount();
    $('footer').innerHTML =
      '<span class="msg' + (left ? '' : ' ok') + '">' + (left ? '모든 항목을 정리하면 시작할 수 있어요.' : '모두 정리했어요. 좋은 하루 보내세요!') + '</span>' +
      '<button type="button" class="btn btn-primary btn-large" data-action="start"' + (left ? ' disabled' : '') + '>오늘 시작 ' +
      '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M5 12h14"/><path d="M12 5l7 7-7 7"/></svg></button>';
  }

  var ICONS = {
    sun: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M2 12h2M20 12h2M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4"/></svg>',
    go: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M5 12h14"/><path d="M12 5l7 7-7 7"/></svg>',
    cal: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><rect x="3" y="5" width="18" height="16" rx="2"/><path d="M3 10h18M8 3v4M16 3v4"/></svg>',
    split: '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" aria-hidden="true"><path d="M4 6h16M4 12h10M4 18h6"/></svg>'
  };
  function head(icon, title, sub) {
    return '<div class="panel-head"><span class="icon ' + icon + '">' + ICONS[icon] + '</span>' +
      '<div><h2>' + title + '</h2><div class="small muted" id="panel-sub">' + sub + '</div></div></div>';
  }
  var cancelBtn = '<button type="button" class="btn" data-action="cancel">취소</button>';

  function renderPanel() {
    var p = $('panel');
    var cur = item(state.modeId);

    if (state.mode === 'migrate') {
      p.innerHTML = head('go', '오늘로 옮기기', '1단계 · 원문을 보고 다시 적기') +
        '<span class="label">원문</span>' +
        '<div class="original">' + esc(cur.text) + '</div>' +
        '<label class="label" for="retype">직접 다시 적기</label>' +
        '<input id="retype" class="retype" autocomplete="off" spellcheck="false" placeholder="위 문장을 보면서 적어 주세요">' +
        '<div class="meter"><div id="meter" style="width:0%"></div></div>' +
        '<span class="ratio" id="ratio"></span>' +
        '<span class="paste-note" id="paste-note">붙여넣기는 막혀 있어요</span>' +
        '<div class="panel-buttons">' + cancelBtn +
        '<button type="button" class="btn btn-primary" id="confirm-migrate" data-action="confirm-migrate" disabled>옮기기 ⏎</button></div>';
      updateMigrate();
      return;
    }

    if (state.mode === 'postpone') {
      var quick = [['내일', 1], ['모레', 2], ['일주일 뒤', 7]].map(function (q) {
        return '<button type="button" class="btn' + (state.day === q[1] ? ' on' : '') + '" data-action="day" data-day="' + q[1] + '">' + q[0] + '</button>';
      }).join('');
      var days = '<span></span><span></span>';
      for (var d = 1; d <= 31; d++) {
        days += '<button type="button" class="day' + (state.day === d ? ' on' : '') + '" data-action="day" data-day="' + d + '" aria-label="' + dayLabel(d) + '">' + d + '</button>';
      }
      p.innerHTML = head('cal', '미루기', '그날 아침 정리에 다시 나와요') +
        '<div class="original sm">' + esc(cur.text) + '</div>' +
        '<div class="quick">' + quick + '</div>' +
        '<div class="calendar card"><div class="head"><span>2026년 12월</span><span class="muted">‹ ›</span></div>' +
        '<div class="grid"><span class="wd sun">일</span><span class="wd">월</span><span class="wd">화</span><span class="wd">수</span><span class="wd">목</span><span class="wd">금</span><span class="wd">토</span>' +
        days + '</div></div>' +
        '<div class="postpone-label">' + dayLabel(state.day) + ' 아침에 다시 나와요</div>' +
        '<div class="panel-buttons">' + cancelBtn + '<button type="button" class="btn btn-primary" data-action="confirm-postpone">미루기</button></div>';
      return;
    }

    if (state.mode === 'split') {
      var rows = state.parts.map(function (v, i) {
        return '<label class="add-field"><span class="circle sm" aria-hidden="true"></span>' +
          '<span class="sr-only">작은 일 ' + (i + 1) + '</span>' +
          '<input data-part="' + i + '" value="' + esc(v) + '" placeholder="작은 일 ' + (i + 1) + '"></label>';
      }).join('');
      p.innerHTML = head('split', '쪼개기', '바로 손댈 수 있는 작은 일로') +
        '<div class="original sm">' + esc(cur.text) + '</div>' +
        '<p class="small muted" style="font-size:13px">나눈 일은 각각 새 일로 오늘에 들어가요.</p>' +
        rows +
        '<button type="button" class="btn btn-ghost" style="align-self:flex-start;padding-left:0" data-action="add-part">+ 한 줄 더</button>' +
        '<div class="panel-buttons">' + cancelBtn + '<button type="button" class="btn btn-primary" data-action="confirm-split">쪼개기</button></div>';
      return;
    }

    var list = todayList();
    p.innerHTML = head('sun', '오늘 할 일', '11월 30일 (월)') +
      '<label class="add-field"><span class="plus" aria-hidden="true">+</span><span class="sr-only">새 할 일</span>' +
      '<input id="new-item" placeholder="오늘 새로 생각난 일 추가 (Enter)"></label>' +
      '<div class="today-list">' +
      (list.length ? list.map(function (t) {
        return '<div class="today-row' + (t.done ? ' done' : '') + '">' +
          (t.done ? '<span class="circle sm filled k-done" aria-hidden="true">✓</span>' : '<span class="circle sm" aria-hidden="true"></span>') +
          '<span class="t">' + esc(t.text) + '</span>' +
          (t.carry > 0 ? '<span class="chip' + (t.carry >= OVER ? ' red' : '') + '">↻' + t.carry + '</span>' : '') +
          (t.note ? '<span class="note">' + t.note + '</span>' : '') +
          (t.removeIndex !== undefined ? '<button type="button" class="icon-btn" aria-label="빼기" data-action="remove-new" data-index="' + t.removeIndex + '">✕</button>' : '') +
          '</div>';
      }).join('') : '<p class="empty">왼쪽 항목을 옮기거나 새로 적으면 여기에 쌓여요.</p>') +
      '</div>';
  }

  /** 베껴 쓰기 칸이 바뀔 때는 패널 전체를 다시 그리지 않는다(한글 조합·커서 유지). */
  function updateMigrate() {
    var cur = item(state.modeId);
    var r = ratio(cur.text, state.typed);
    var typedOk = state.typed.trim().length > 0;
    if (typedOk && r >= THRESHOLD) state.passed[cur.id] = true;
    var passed = !!state.passed[cur.id] && typedOk;
    var pct = passed ? 100 : Math.min(100, Math.round(r / THRESHOLD * 100));

    $('meter').style.width = (typedOk ? pct : 0) + '%';
    $('meter').className = passed ? 'ok' : '';
    $('ratio').className = 'ratio' + (passed ? ' ok' : '');
    $('ratio').textContent = passed ? '✓ 통과했어요. 자유롭게 다듬은 뒤 옮기세요.' : '원문과 ' + Math.round((typedOk ? r : 0) * 100) + '% 일치 · 80% 이상이면 통과';
    $('panel-sub').textContent = passed ? '2단계 · 필요하면 다듬기' : '1단계 · 원문을 보고 다시 적기';
    $('paste-note').className = 'paste-note' + (state.pasteBlocked ? ' warn' : '');
    $('paste-note').textContent = state.pasteBlocked ? '붙여넣기는 막혀 있어요. 직접 적어 주세요.' : '붙여넣기는 막혀 있어요';
    $('confirm-migrate').disabled = !passed;
  }

  function renderOverlay() {
    var o = state.overlay;
    if (!o) { $('overlay').innerHTML = ''; return; }
    var snoozed = o === 'snoozed';
    $('overlay').innerHTML = '<div class="overlay"><div class="box" role="dialog" aria-modal="true">' +
      '<div class="big" style="background:var(' + (snoozed ? '--warning-strong' : '--success-strong') + ')">' + (snoozed ? '1h' : '✓') + '</div>' +
      '<h2 style="font-size:20px">' + (snoozed ? '1시간 뒤에 다시 열려요' : '오늘을 시작했어요') + '</h2>' +
      '<p class="muted">' + (snoozed ? '비상 탈출은 하루에 한 번만 쓸 수 있어요.' : '정리 화면이 닫히고 플로팅 창으로 바뀌어요.') + '</p>' +
      '<div style="display:flex;gap:8px;padding-top:6px">' +
      '<button type="button" class="btn" data-action="reset">처음부터 다시</button>' +
      '<a class="btn btn-primary" style="text-decoration:none" href="floating.html">플로팅 창 보기</a></div></div></div>';
  }

  function render() {
    renderProgress(); renderGroups(); renderStats(); renderList(); renderFooter(); renderPanel(); renderOverlay();
  }

  // ---------- 이벤트 ----------
  document.addEventListener('click', function (e) {
    var el = e.target.closest('[data-action]');
    if (!el || el.disabled) return;
    var id = el.dataset.id !== undefined ? Number(el.dataset.id) : null;
    var it = id !== null ? item(id) : null;
    var cur = item(state.modeId);

    switch (el.dataset.action) {
      case 'migrate': case 'postpone': case 'split': setMode(el.dataset.action, id); break;
      case 'drop': decide(id, { kind: 'drop', label: it.group === 'inbox' ? '삭제함' : '지움', today: [] }); break;
      case 'add': decide(id, { kind: 'add', label: '오늘에 추가함', today: [{ text: it.text, done: false, carry: 0 }] }); break;
      case 'done': decide(id, { kind: 'done', label: '완료로 기록함', today: [{ text: it.text, done: true, carry: 0 }] }); break;
      case 'undo': delete state.decisions[id]; render(); break;
      case 'cancel': state.mode = 'overview'; state.modeId = null; render(); break;
      case 'confirm-migrate': confirmMigrate(); break;
      case 'day': state.day = Number(el.dataset.day); renderPanel(); break;
      case 'confirm-postpone':
        decide(cur.id, { kind: 'postpone', label: '12/' + state.day + ' ' + dayLabel(state.day).split(' ')[2] + '로 미룸', today: [] });
        break;
      case 'add-part': state.parts.push(''); renderPanel(); document.querySelector('[data-part="' + (state.parts.length - 1) + '"]').focus(); break;
      case 'confirm-split':
        var parts = state.parts.map(function (s) { return s.trim(); }).filter(Boolean);
        if (!parts.length) return;
        decide(cur.id, { kind: 'split', label: '쪼갬 · ' + parts.join(' / '), today: parts.map(function (t) { return { text: t, done: false, carry: 0 }; }) });
        break;
      case 'remove-new': state.newItems.splice(Number(el.dataset.index), 1); render(); break;
      case 'start': if (!leftCount()) { state.overlay = 'started'; renderOverlay(); } break;
      case 'snooze': state.overlay = 'snoozed'; renderOverlay(); break;
      case 'reset': reset(); render(); break;
    }
  });

  function confirmMigrate() {
    var cur = item(state.modeId);
    var text = state.typed.trim();
    if (!state.passed[cur.id] || !text) return;
    decide(cur.id, {
      kind: 'migrate',
      label: text === cur.text ? '오늘로 옮김' : '오늘로 옮김 · ' + text,
      today: [{ text: text, done: false, carry: cur.carry + 1 }]
    });
  }

  document.addEventListener('input', function (e) {
    if (e.target.id === 'retype') {
      state.typed = e.target.value;
      state.pasteBlocked = false;
      updateMigrate();
    } else if (e.target.dataset.part !== undefined) {
      state.parts[Number(e.target.dataset.part)] = e.target.value;
    }
  });

  document.addEventListener('keydown', function (e) {
    if (e.key !== 'Enter' || e.isComposing) return;
    if (e.target.id === 'retype') {
      e.preventDefault();
      confirmMigrate();
    } else if (e.target.id === 'new-item') {
      var t = e.target.value.trim();
      if (!t) return;
      state.newItems.push(t);
      render();
      $('new-item').focus();
    }
  });

  // 붙여넣기·끌어다 놓기 차단
  ['paste', 'drop'].forEach(function (type) {
    document.addEventListener(type, function (e) {
      if (e.target.id !== 'retype') return;
      e.preventDefault();
      state.pasteBlocked = true;
      updateMigrate();
    });
  });

  render();
})();
