(function () {
  var s = document.getElementById('scroll');
  var off = document.querySelectorAll('[data-cl-off]').length;
  var top = document.getElementById('m0');
  return JSON.stringify({
    before: window.__before, first: window.__first, steps: window.__steps,
    saver: window.__clSaver ? { found: window.__clSaver.found, off: window.__clSaver.off,
      list: window.__clSaver.list && window.__clSaver.list.id } : null,
    offNow: off, scrollTop: s.scrollTop, scrollHeight: s.scrollHeight,
    topShown: top && !top.hasAttribute('data-cl-off') && top.firstElementChild && getComputedStyle(top.firstElementChild).display !== 'none'
  });
})()
