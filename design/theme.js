// 라이트/다크 전환. 주소의 ?theme=dark|light 가 우선, 없으면 지난 선택, 없으면 시스템 설정.
(function () {
  var param = new URLSearchParams(location.search).get('theme');
  var saved = null;
  try { saved = localStorage.getItem('bj-theme'); } catch (e) { /* 저장소를 못 쓰는 환경 */ }
  var theme = param || saved;
  if (theme === 'dark' || theme === 'light') document.documentElement.dataset.theme = theme;
  // 목록 페이지의 미리보기 안에서는 시안 도구 막대를 숨긴다.
  if (window.self !== window.top) document.documentElement.classList.add('embedded');

  window.bjCurrentTheme = function () {
    return document.documentElement.dataset.theme ||
      (matchMedia('(prefers-color-scheme: dark)').matches ? 'dark' : 'light');
  };

  window.bjToggleTheme = function () {
    var next = window.bjCurrentTheme() === 'dark' ? 'light' : 'dark';
    document.documentElement.dataset.theme = next;
    try { localStorage.setItem('bj-theme', next); } catch (e) { /* 무시 */ }
    document.dispatchEvent(new CustomEvent('bj-theme', { detail: next }));
  };
})();
