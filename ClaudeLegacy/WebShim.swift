import Foundation

enum WebShim {
    /// Presents the web view as a recent Safari so the site's "out of date" check passes.
    static let newerUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1"
    static let honestUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 16_4_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/16.4.1 Mobile/15E148 Safari/604.1"

    static var userAgent: String {
        let spoof = UserDefaults.standard.object(forKey: "spoofUA") as? Bool ?? true
        return spoof ? newerUserAgent : honestUserAgent
    }

    /// Runs on every page before the site's own code: fills in newer JavaScript features,
    /// paints the page black, hides "out of date" notices, and reports errors to the app.
    static var script: String {
        let css = Provider.darkCSS
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "`", with: "\\`")
            .replacingOccurrences(of: "\n", with: " ")
        // TEST_NOHIDE is only used by the automated simulator test.
        let noHide = ProcessInfo.processInfo.environment["TEST_NOHIDE"] != nil ? "window.__noHide = true;" : ""
        return noHide + #"""
        (function () {
          var posted = 0, postedSince = Date.now();
          function post(msg) {
            // at most 20 notes a minute, so a page that logs errors in a loop can't flood the app
            var now = Date.now();
            if (now - postedSince > 60000) { posted = 0; postedSince = now; }
            if (++posted > 20) return;
            try { window.webkit.messageHandlers.jsError.postMessage(String(msg).slice(0, 500)); } catch (e) {}
          }
          try {
            if (!Promise.withResolvers) {
              Promise.withResolvers = function () {
                var resolve, reject;
                var promise = new Promise(function (a, b) { resolve = a; reject = b; });
                return { promise: promise, resolve: resolve, reject: reject };
              };
            }
            if (!Object.groupBy) {
              Object.groupBy = function (items, fn) {
                var out = Object.create(null), i = 0;
                for (var x of items) { var k = fn(x, i++); (out[k] || (out[k] = [])).push(x); }
                return out;
              };
            }
            if (!Map.groupBy) {
              Map.groupBy = function (items, fn) {
                var out = new Map(), i = 0;
                for (var x of items) { var k = fn(x, i++); if (!out.has(k)) out.set(k, []); out.get(k).push(x); }
                return out;
              };
            }
            if (!Array.fromAsync) {
              Array.fromAsync = async function (items, fn) {
                var out = [], i = 0;
                for await (var x of items) { out.push(fn ? await fn(x, i) : x); i++; }
                return out;
              };
            }
            if (!URL.canParse) {
              URL.canParse = function (u, b) { try { new URL(u, b); return true; } catch (e) { return false; } };
            }
            if (typeof AbortSignal !== 'undefined' && !AbortSignal.any) {
              AbortSignal.any = function (signals) {
                var c = new AbortController();
                signals.forEach(function (s) {
                  if (s.aborted) c.abort(s.reason);
                  else s.addEventListener('abort', function () { c.abort(s.reason); });
                });
                return c.signal;
              };
            }
            var sp = Set.prototype;
            function keys(o) { return Array.from(o.keys ? o.keys() : o); }
            if (!sp.union) sp.union = function (o) { var r = new Set(this); keys(o).forEach(function (v) { r.add(v); }); return r; };
            if (!sp.intersection) sp.intersection = function (o) { var r = new Set(); Array.from(this).forEach(function (v) { if (o.has(v)) r.add(v); }); return r; };
            if (!sp.difference) sp.difference = function (o) { var r = new Set(); Array.from(this).forEach(function (v) { if (!o.has(v)) r.add(v); }); return r; };
            if (!sp.symmetricDifference) sp.symmetricDifference = function (o) { var r = new Set(this); keys(o).forEach(function (v) { if (r.has(v)) r.delete(v); else r.add(v); }); return r; };
            if (!sp.isSubsetOf) sp.isSubsetOf = function (o) { return Array.from(this).every(function (v) { return o.has(v); }); };
            if (!sp.isSupersetOf) sp.isSupersetOf = function (o) { var s = this; return keys(o).every(function (v) { return s.has(v); }); };
            if (!sp.isDisjointFrom) sp.isDisjointFrom = function (o) { return !Array.from(this).some(function (v) { return o.has(v); }); };

            if (!Promise.try) {
              Promise.try = function (fn) {
                var args = Array.prototype.slice.call(arguments, 1);
                return new Promise(function (resolve) { resolve(fn.apply(null, args)); });
              };
            }
            if (window.ReadableStream && !ReadableStream.prototype[Symbol.asyncIterator]) {
              ReadableStream.prototype[Symbol.asyncIterator] = function () {
                var reader = this.getReader();
                return {
                  next: function () { return reader.read(); },
                  return: function () { reader.releaseLock(); return Promise.resolve({ done: true, value: undefined }); },
                  [Symbol.asyncIterator]: function () { return this; }
                };
              };
              ReadableStream.prototype.values = ReadableStream.prototype[Symbol.asyncIterator];
            }
            if (window.Element && !Element.prototype.checkVisibility) {
              Element.prototype.checkVisibility = function () { return !!(this.offsetWidth || this.offsetHeight || this.getClientRects().length); };
            }
            if (typeof Iterator === 'undefined') {
              var IterProto = Object.getPrototypeOf(Object.getPrototypeOf([][Symbol.iterator]()));
              var IteratorShim = function Iterator() {};
              IteratorShim.prototype = IterProto;
              IteratorShim.from = function (o) { return o[Symbol.iterator] ? o[Symbol.iterator]() : o; };
              window.Iterator = IteratorShim;
              var wrap = function (it) { return { [Symbol.iterator]: function () { return it; } }; };
              IterProto.map = function (fn) { var s = this; return (function* () { var i = 0; for (var x of wrap(s)) yield fn(x, i++); })(); };
              IterProto.filter = function (fn) { var s = this; return (function* () { var i = 0; for (var x of wrap(s)) if (fn(x, i++)) yield x; })(); };
              IterProto.take = function (n) { var s = this; return (function* () { var i = 0; if (n <= 0) return; for (var x of wrap(s)) { yield x; if (++i >= n) return; } })(); };
              IterProto.drop = function (n) { var s = this; return (function* () { var i = 0; for (var x of wrap(s)) if (i++ >= n) yield x; })(); };
              IterProto.flatMap = function (fn) { var s = this; return (function* () { var i = 0; for (var x of wrap(s)) yield* wrap(fn(x, i++)[Symbol.iterator]()); })(); };
              IterProto.toArray = function () { return Array.from(wrap(this)); };
              IterProto.forEach = function (fn) { var i = 0; for (var x of wrap(this)) fn(x, i++); };
              IterProto.some = function (fn) { var i = 0; for (var x of wrap(this)) if (fn(x, i++)) return true; return false; };
              IterProto.every = function (fn) { var i = 0; for (var x of wrap(this)) if (!fn(x, i++)) return false; return true; };
              IterProto.find = function (fn) { var i = 0; for (var x of wrap(this)) if (fn(x, i++)) return x; return undefined; };
              IterProto.reduce = function (fn, init) { var acc = init, first = arguments.length < 2, i = 0; for (var x of wrap(this)) { if (first) { acc = x; first = false; } else acc = fn(acc, x, i); i++; } return acc; };
            }
            if (!window.requestIdleCallback) {
              window.requestIdleCallback = function (cb) { return setTimeout(function () { cb({ didTimeout: false, timeRemaining: function () { return 10; } }); }, 1); };
              window.cancelIdleCallback = function (id) { clearTimeout(id); };
            }
          } catch (e) { post('shim: ' + e); }



          // Downloads of files the page builds in memory (blob: links). The page clicks a hidden download link and then
          // immediately discards the file, which the iPhone's own download system is too slow to catch. So take the file
          // right away, send it to the app in pieces, and let the app save it and open the share sheet.
          try {
            var realAnchorClick = HTMLAnchorElement.prototype.click;
            var sendCount = 0;
            var sendBlob = function (blob, name) {
              var id = String(Date.now()) + '-' + (sendCount++);
              var reader = new FileReader();
              reader.onload = function () {
                var text = String(reader.result), base64 = text.slice(text.indexOf(',') + 1);
                var piece = 1000000 - (1000000 % 4), total = Math.max(1, Math.ceil(base64.length / piece));
                for (var i = 0; i < total; i++) {
                  window.webkit.messageHandlers.saveFile.postMessage({ id: id, name: name, index: i, total: total, data: base64.slice(i * piece, (i + 1) * piece) });
                }
              };
              reader.onerror = function () { post('download read failed'); };
              reader.readAsDataURL(blob);
            };
            var takeBlobLink = function (a) {
              if (!a || !a.href || !/^blob:/.test(a.href) || !a.hasAttribute('download')) return false;
              var name = a.getAttribute('download') || 'download';
              post('download from blob: ' + name);
              fetch(a.href).then(function (r) { return r.blob(); }).then(function (b) { sendBlob(b, name); })
                .catch(function (e) { post('download failed: ' + e); });
              return true;
            };
            HTMLAnchorElement.prototype.click = function () {
              if (takeBlobLink(this)) return;
              return realAnchorClick.apply(this, arguments);
            };
            document.addEventListener('click', function (e) {
              var a = e.target && e.target.closest ? e.target.closest('a') : null;
              if (a && takeBlobLink(a)) { e.preventDefault(); e.stopImmediatePropagation(); }
            }, true);
          } catch (e) { post('download hook: ' + e); }

          // Tell the page it is running as an installed app, so it skips "open the app" and "add to home screen" prompts.
          try {
            Object.defineProperty(navigator, 'standalone', { get: function () { return true; }, configurable: true });
            var realMatchMedia = window.matchMedia.bind(window);
            window.matchMedia = function (q) {
              var text = String(q);
              var standalone = /display-mode:\s*(standalone|minimal-ui)/i.test(text);
              var browser = /display-mode:\s*browser/i.test(text);
              if (!standalone && !browser) return realMatchMedia(q);
              return {
                matches: standalone, media: text, onchange: null,
                addListener: function () {}, removeListener: function () {},
                addEventListener: function () {}, removeEventListener: function () {},
                dispatchEvent: function () { return false; }
              };
            };
          } catch (e) { post('standalone: ' + e); }

          try {
            var style = document.createElement('style');
            style.textContent = `__CSS__`;
            (document.head || document.documentElement).appendChild(style);
          } catch (e) { post('css: ' + e); }

          // Removes "out of date" notices and "get the app" prompts, so the page behaves like it is already inside the app.
          var outdated = /software is out of date|browser is out of date|update your browser|unsupported browser/i;
          var appPrompt = /$^/;
          var appButton = /$^/;
          function unlock() {
            [document.body, document.documentElement].forEach(function (el) {
              if (!el) return;
              el.style.removeProperty('pointer-events');
              el.style.removeProperty('overflow');
              el.removeAttribute('data-scroll-locked');
            });
          }
          // Scans only the given part of the page (new pieces), never the whole chat on every change:
          // walking every line of a long chat several times a second while a reply streams in made
          // iOS 16 close the page for using too much memory and CPU.
          function hideOverlays(root) {
            try {
              if (window.__noHide || !document.body) return;
              root = root || document.body;
              if (root.nodeType === 3) root = root.parentElement;
              if (!root || root.nodeType !== 1) return;
              var w = document.createTreeWalker(root, NodeFilter.SHOW_TEXT, null);
              var n, hidAny = false, seen = 0;
              while ((n = w.nextNode())) {
                if (++seen > 4000) break;
                var t = n.nodeValue || '';
                if (!t || t.length > 400) continue;
                var el = n.parentElement;
                if (!el) continue;
                if (outdated.test(t)) {
                  var hops = 0;
                  while (el.parentElement && hops < 4 && el.parentElement !== document.body &&
                         (el.parentElement.textContent || '').length < 500) { el = el.parentElement; hops++; }
                  el.style.display = 'none';
                } else if (appPrompt.test(t)) {
                  // climb to the pop-up's outermost wrapper (a direct child of <body>) and remove it with its backdrop
                  var start = el;
                  while (el.parentElement && el.parentElement !== document.body) el = el.parentElement;
                  if (el && el !== document.body && (el.textContent || '').length < 800) { el.style.display = 'none'; hidAny = true; }
                  else {
                    // a banner inside the page: hide the nearest fixed or sticky box around the text
                    var box = start, climbed = 0;
                    while (box && box !== document.body && climbed < 8) {
                      var pos = getComputedStyle(box).position;
                      if (pos === 'fixed' || pos === 'sticky') { box.style.display = 'none'; hidAny = true; break; }
                      box = box.parentElement; climbed++;
                    }
                  }
                } else if (appButton.test(t)) {
                  var b = el.closest('button, a, [role="button"]') || el;
                  b.style.display = 'none';
                }
              }
              if (hidAny) unlock();
            } catch (e) {}
          }
          var hideTimer = null, pending = [];
          function scheduleHide(records) {
            for (var i = 0; i < records.length && pending.length < 60; i++) {
              var added = records[i].addedNodes;
              for (var j = 0; j < added.length && pending.length < 60; j++) {
                var a = added[j];
                // skip single words typed into a streaming reply; pop-ups arrive as elements
                if (a.nodeType === 1) pending.push(a);
              }
            }
            if (hideTimer || !pending.length) return;
            hideTimer = setTimeout(function () {
              hideTimer = null;
              var list = pending; pending = [];
              for (var k = 0; k < list.length; k++) if (list[k].isConnected) hideOverlays(list[k]);
            }, 400);
          }
          try { new MutationObserver(scheduleHide).observe(document.documentElement, { childList: true, subtree: true }); } catch (e) {}
          // Full checks every 2 s while the page starts, then only every 15 s.
          var fullChecks = 0;
          var fullTimer = setInterval(function () {
            hideOverlays();
            if (++fullChecks >= 10) { clearInterval(fullTimer); setInterval(hideOverlays, 15000); }
          }, 2000);

          // Memory saver for long chats. On iOS 16 every message stays drawn after it scrolls away, and each code
          // block keeps its own scroll layer, so scrolling up through a long chat used up the page's memory and iOS
          // closed it. Messages far above or below the screen are now emptied (their children hidden) while keeping
          // their exact height, so the scroll position never jumps; they are drawn again well before they come back.
          try {
            if (window.IntersectionObserver && !window.__noSaver) {
              var saverCss = document.createElement('style');
              saverCss.textContent = '[data-cl-off]{box-sizing:border-box!important;height:var(--cl-h)!important;min-height:var(--cl-h)!important;overflow:hidden!important}' +
                '[data-cl-off]>*{display:none!important}';
              (document.head || document.documentElement).appendChild(saverCss);
              var saver = window.__clSaver = { list: null, io: null, mo: null, off: 0, found: 0 };
              var scrollOf = function (el) {
                for (var p = el; p && p !== document.body && p !== document.documentElement; p = p.parentElement) {
                  var oy = getComputedStyle(p).overflowY;
                  if ((oy === 'auto' || oy === 'scroll') && p.scrollHeight > p.clientHeight + 200) return p;
                }
                return null;
              };
              var findList = function () {
                var vh = window.innerHeight || 600;
                var start = document.elementFromPoint((window.innerWidth || 300) / 2, vh / 2);
                if (!start) return null;
                var scroller = scrollOf(start);
                var top = scroller || document.body, best = null;
                for (var p = start.parentElement; p && p !== top && p !== document.documentElement; p = p.parentElement) {
                  if (p.childElementCount >= 4 && p.offsetHeight > vh * 1.5) {
                    // a chat list: its children are stacked one under the other and fill it
                    var sum = 0;
                    for (var c = p.firstElementChild; c; c = c.nextElementSibling) sum += c.offsetHeight;
                    if (sum >= p.offsetHeight * 0.8 && sum <= p.offsetHeight * 1.2) best = p;   // keep the highest such list
                  }
                }
                return best ? { list: best, scroller: scroller } : null;
              };
              var turnOn = function (el) {
                if (el.hasAttribute('data-cl-off')) return;
                var h = el.offsetHeight;
                if (!h) return;
                var kids = el.parentElement ? el.parentElement.children : null;
                // never empty the last few messages (the one being written and the newest replies)
                if (kids && Array.prototype.indexOf.call(kids, el) >= kids.length - 4) return;
                el.style.setProperty('--cl-h', h + 'px');
                el.setAttribute('data-cl-off', '');
                saver.off++;
              };
              var turnOff = function (el) {
                if (!el.hasAttribute('data-cl-off')) return;
                el.removeAttribute('data-cl-off');
                el.style.removeProperty('--cl-h');
                saver.off--;
              };
              var watchAll = function () {
                if (!saver.list) return;
                if (saver.io) saver.io.disconnect();
                var kids = saver.list.children;
                for (var i = 0; i < kids.length; i++) turnOff(kids[i]);
                saver.off = 0;
                saver.io = new IntersectionObserver(function (entries) {
                  entries.forEach(function (e) { if (e.isIntersecting) turnOff(e.target); else turnOn(e.target); });
                }, { root: saver.scroller || null, rootMargin: '2500px 0px 2500px 0px' });
                for (var j = 0; j < kids.length; j++) saver.io.observe(kids[j]);
              };
              var connect = function () {
                if (saver.list && saver.list.isConnected) return;
                if (saver.io) { saver.io.disconnect(); saver.io = null; }
                if (saver.mo) { saver.mo.disconnect(); saver.mo = null; }
                saver.list = null; saver.off = 0;
                var f = findList();
                if (!f) return;
                saver.list = f.list; saver.scroller = f.scroller; saver.found++;
                saver.mo = new MutationObserver(function (recs) {
                  recs.forEach(function (r) {
                    for (var i = 0; i < r.addedNodes.length; i++) if (r.addedNodes[i].nodeType === 1 && saver.io) saver.io.observe(r.addedNodes[i]);
                  });
                });
                saver.mo.observe(saver.list, { childList: true });
                watchAll();
              };
              setInterval(connect, 3000);
              var resizeTimer = null;
              window.addEventListener('resize', function () {
                clearTimeout(resizeTimer);
                resizeTimer = setTimeout(watchAll, 500);   // heights change with the width: measure again
              });
            }
          } catch (e) { post('saver: ' + e); }

          var oldError = console.error;
          console.error = function () {
            post('console: ' + Array.prototype.slice.call(arguments).join(' ').slice(0, 300));
            return oldError.apply(console, arguments);
          };
          window.addEventListener('error', function (e) {
            post((e.message || 'error') + ' @ ' + (e.filename || '') + ':' + (e.lineno || 0) + ' [' + location.href + ']');
          });
          window.addEventListener('unhandledrejection', function (e) {
            var r = e.reason;
            post('promise: ' + (r && (r.stack || r.message) || r) + ' [' + location.href + ']');
          });
        })();
        """#.replacingOccurrences(of: "__CSS__", with: css)
    }
}
