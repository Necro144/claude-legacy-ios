(function () {
  var s = document.getElementById('scroll');
  window.__first = { saver: window.__clSaver ? { found: window.__clSaver.found, off: window.__clSaver.off } : null,
                     scrollTop: s.scrollTop, scrollHeight: s.scrollHeight };
  window.__steps = 0;
  var t = setInterval(function () {
    s.scrollTop = Math.max(0, s.scrollTop - 700);
    window.__steps++;
    if (s.scrollTop === 0) clearInterval(t);
  }, 120);
  return JSON.stringify(window.__first);
})()
