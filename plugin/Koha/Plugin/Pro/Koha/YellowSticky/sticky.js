/* Koha Yellow Sticky: sticky notes on the staff home page.
 *
 * Runs only on the staff home page (body#main_intranet-main). It adds a yellow
 * "Add a sticky note" button at the bottom of the main menu, and stacks the notes
 * (up to 10, shared by all staff) in the top right corner. Click a note to bring it up
 * close; click it again and it dissolves away for good. Esc or a click outside the note
 * puts it back on the stack instead. Web addresses in a note that is up close are links.
 */
(function () {
  'use strict';

  var SETUP = window.YellowStickySetup || {};
  var API = SETUP.api || '/api/v1/contrib/yellowsticky/notes';
  var MAX = SETUP.max || 10;
  var MAX_LENGTH = SETUP.max_length || 500;
  var LANG = pickLanguage(document.documentElement.lang);
  var REDUCED = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  var notes = [];
  var board, addButton, toast;
  var busy = false;

  function start() {
    if (!document.body || document.body.id !== 'main_intranet-main') return;
    if (document.getElementById('ys-style')) return;

    var style = document.createElement('style');
    style.id = 'ys-style';
    style.textContent = SETUP.css || '';
    document.head.appendChild(style);

    placeButton();
    board = el('div', 'ys-board');
    board.setAttribute('aria-label', T('board_label'));
    board.setAttribute('role', 'region');
    document.body.appendChild(board);
    placeBoard();
    window.addEventListener('resize', placeBoard);

    request('GET', API).then(function (list) {
      notes = (list || []).map(inMyLanguage);
      render();
    }, function (err) {
      showToast(err.message);
    });
  }

  // ------------------------------------------------------------ talking to Koha

  function request(method, url, body) {
    var headers = { Accept: 'application/json' };
    var token = document.querySelector('meta[name="csrf-token"]');
    if (token) headers['CSRF-TOKEN'] = token.getAttribute('content');
    if (body) headers['Content-Type'] = 'application/json';
    return fetch(url, {
      method: method,
      credentials: 'same-origin',
      headers: headers,
      body: body ? JSON.stringify(body) : undefined
    }).then(function (res) {
      if (res.status === 204) return null;
      return res.json().catch(function () { return null; }).then(function (data) {
        if (res.ok) return data;
        var code = data && data.code;
        var msg = code === 'empty' ? T('err_empty') :
          code === 'too_long' ? T('err_too_long', { max: MAX_LENGTH }) :
          code === 'full' ? T('err_full', { max: MAX }) :
          res.status === 401 ? T('err_session') :
          res.status === 403 ? T('err_forbidden') :
          T('err_unavailable', { status: res.status });
        var e = new Error(msg);
        e.status = res.status;
        e.code = code;
        throw e;
      });
    }, function () {
      throw new Error(T('err_network'));
    });
  }

  // ------------------------------------------------------------ the button on the main menu

  var ICON = '<svg viewBox="0 0 24 24" aria-hidden="true"><path fill="#f7df3c" stroke="#6b5a00" stroke-width="1.5" ' +
    'd="M4 3.5h16a.5.5 0 0 1 .5.5v11L15 20.5H4a.5.5 0 0 1-.5-.5V4a.5.5 0 0 1 .5-.5z"/>' +
    '<path fill="#fff9b8" stroke="#6b5a00" stroke-width="1.5" stroke-linejoin="round" d="M20.5 15H15v5.5"/>' +
    '<path stroke="#6b5a00" stroke-width="1.5" stroke-linecap="round" d="M8 8.5h8M8 12h5"/></svg>';

  function placeButton() {
    var row = el('div', 'row ys-add-row');
    var col = el('div', 'col-sm-12');
    addButton = el('button', 'ys-add');
    addButton.type = 'button';
    addButton.addEventListener('click', openForm);
    toast = el('span', 'ys-toast');
    toast.setAttribute('role', 'status');
    col.appendChild(addButton);
    col.appendChild(toast);
    row.appendChild(col);

    // At the bottom of the main menu: just above the Koha version line.
    var version = document.getElementById('koha_version');
    var versionRow = version && version.closest('.row');
    if (versionRow && versionRow.parentNode) {
      versionRow.parentNode.insertBefore(row, versionRow);
    } else {
      var menu = document.querySelector('#container-main .col-sm-9') || document.getElementById('container-main') || document.body;
      menu.appendChild(row);
    }
    updateButton();
  }

  function updateButton() {
    var full = notes.length >= MAX;
    addButton.disabled = full;
    addButton.innerHTML = ICON + '<span></span>';
    addButton.lastChild.textContent = full ? T('board_full', { max: MAX }) : T('add_button');
    addButton.title = full ? T('board_full_hint') : '';
  }

  function showToast(msg) {
    if (!toast) return;
    toast.textContent = msg || '';
    clearTimeout(showToast.timer);
    if (msg) showToast.timer = setTimeout(function () { toast.textContent = ''; }, 8000);
  }

  // ------------------------------------------------------------ the stack in the corner

  function placeBoard() {
    // Just below Koha's header, so the notes never hide the menus or the search box.
    var top = 24;
    ['header', '#sub-header', '.navbar', '#header_search'].forEach(function (sel) {
      var h = document.querySelector(sel);
      if (h) top = Math.max(top, h.getBoundingClientRect().bottom + window.scrollY + 18);
    });
    board.style.setProperty('--ys-top', Math.round(Math.min(top, 220)) + 'px');
  }

  // A tilt of its own for each note, the same every time the page loads.
  function tilt(id) {
    var h = Math.imul(id + 1, 2654435761) >>> 0;
    return ((h % 13) - 6) * 0.6;
  }

  function render() {
    board.innerHTML = '';
    var n = notes.length;
    notes.forEach(function (note, i) {
      var depth = n - 1 - i;            // 0 is the newest, on top
      var b = el('button', 'ys-note ys-paper');
      b.type = 'button';
      b.dataset.id = note.id;
      b.style.setProperty('--ys-dx', (-depth * 5) + 'px');
      b.style.setProperty('--ys-dy', (depth * 9) + 'px');
      b.style.setProperty('--ys-r', tilt(note.id) + 'deg');
      b.style.zIndex = 10 + i;
      b.setAttribute('aria-label', note.created_by_name
        ? T('note_label_from', { name: note.created_by_name, text: note.body })
        : T('note_label', { text: note.body }));
      var t = el('div', 'ys-text');
      t.textContent = note.body;
      b.appendChild(t);
      b.addEventListener('click', function () { openNote(note, b); });
      board.appendChild(b);
    });
    if (n > 1) {
      var c = el('span', 'ys-count');
      c.textContent = n;
      c.title = T('count_title', { count: n });
      board.appendChild(c);
    }
    board.style.display = n ? '' : 'none';
    updateButton();
  }

  // ------------------------------------------------------------ a note up close

  function openNote(note, small) {
    if (busy) return;
    busy = true;
    var overlay = el('div', 'ys-overlay');
    var big = el('div', 'ys-big ys-paper ys-open');
    big.setAttribute('role', 'dialog');
    big.setAttribute('aria-modal', 'true');
    big.setAttribute('aria-label', T('note_dialog'));
    big.tabIndex = 0;
    var text = el('div', 'ys-text');
    fillWithLinks(text, note.body);
    big.appendChild(text);
    var news = newsLink(note, function () { back(); });
    if (news) big.appendChild(news);
    var by = el('div', 'ys-by');
    by.textContent = byline(note);
    big.appendChild(by);
    var hint = el('div', 'ys-hint');
    hint.textContent = T('hint_open');
    overlay.appendChild(big);
    overlay.appendChild(hint);
    document.body.appendChild(overlay);

    var back = function () { closeNote(note, small, overlay, big, onKey); };
    var onKey = function (e) {
      if (e.key === 'Escape') back();
      if ((e.key === 'Enter' || e.key === ' ') && document.activeElement === big) { e.preventDefault(); dissolve(note, small, overlay, big, onKey); }
    };
    document.addEventListener('keydown', onKey);
    overlay.addEventListener('click', function (e) { if (e.target === overlay) back(); });
    big.addEventListener('click', function () { dissolve(note, small, overlay, big, onKey); });

    small.classList.add('ys-hidden');
    fade(overlay, 0, 1, 250);
    zoom(big, small, false).then(function () { busy = false; big.focus({ preventScroll: true }); });
  }

  function closeNote(note, small, overlay, big, onKey) {
    if (busy) return;
    busy = true;
    document.removeEventListener('keydown', onKey);
    fade(overlay, 1, 0, 300);
    zoom(big, small, true).then(function () {
      overlay.remove();
      small.classList.remove('ys-hidden');
      small.focus({ preventScroll: true });
      busy = false;
    });
  }

  function dissolve(note, small, overlay, big, onKey) {
    if (busy) return;
    busy = true;
    document.removeEventListener('keydown', onKey);
    var gone = request('DELETE', API + '/' + encodeURIComponent(note.id));
    var hint = overlay.querySelector('.ys-hint');
    if (hint) hint.remove();

    flecks(big.getBoundingClientRect());
    var anim = REDUCED
      ? animate(big, [{ opacity: 1 }, { opacity: 0 }], 250)
      : animate(big, [
          { opacity: 1, filter: getComputedStyle(big).filter, transform: 'scale(1) rotate(0deg)' },
          { opacity: .7, filter: 'blur(2px) drop-shadow(0 7px 7px rgba(60,50,0,.1))', transform: 'scale(1.04) rotate(1deg)', offset: .35 },
          { opacity: 0, filter: 'blur(14px)', transform: 'scale(1.12) rotate(3deg)' }
        ], 750, 'ease-in');
    fade(overlay, 1, 0, 800);

    Promise.all([anim, gone.catch(function (e) { return e; })]).then(function (r) {
      overlay.remove();
      busy = false;
      if (r[1] instanceof Error) {
        small.classList.remove('ys-hidden');
        showToast(T('err_remove', { reason: r[1].message }));
        return;
      }
      notes = notes.filter(function (x) { return x.id !== note.id; });
      render();
    });
  }

  // ------------------------------------------------------------ links in a note

  // What counts as a web address: http://..., https://..., www...., or an IP address with or
  // without a port and path (192.168.1.20:8080/admin). The first group is what comes before it,
  // so that an e-mail address or a longer dotted number isn't mistaken for one.
  var ADDRESS = new RegExp('(^|[^\\w@./-])(' +
    '(?:https?:\\/\\/|www\\.)[^\\s<>"\'.,;:!?/#()\\]][^\\s<>"]*' +
    '|(\\d{1,3}(?:\\.\\d{1,3}){3})(?::\\d{1,5})?(?:[/?#][^\\s<>"]*)?(?![\\w@-]|[.:]\\w)' +
    ')', 'gi');

  // Splits a note's text into [{ text, href }]; href is only there for web addresses, and
  // always starts with http:// or https://.
  function splitLinks(body) {
    var parts = [], at = 0, m;
    ADDRESS.lastIndex = 0;
    while ((m = ADDRESS.exec(body))) {
      if (m[3] && m[3].split('.').some(function (n) { return +n > 255; })) continue;
      var url = trimAddress(m[2]);
      var from = m.index + m[1].length;
      if (from > at) parts.push({ text: body.slice(at, from) });
      parts.push({ text: url, href: /^https?:/i.test(url) ? url : 'http://' + url });
      at = ADDRESS.lastIndex = from + url.length;
    }
    if (at < body.length) parts.push({ text: body.slice(at) });
    return parts;
  }

  // The full stop, comma or closing bracket after an address belongs to the sentence, not to
  // the address. A bracket opened inside the address stays: .../wiki/Koha_(software)
  function trimAddress(url) {
    for (;;) {
      var last = url.slice(-1);
      var open = last === ')' ? '(' : last === ']' ? '[' : '';
      var extra = open ? url.split(last).length > url.split(open).length : /[.,;:!?'*\u2019\u201d\u2026\u00bb]/.test(last);
      if (!extra) return url;
      url = url.slice(0, -1);
    }
  }

  function fillWithLinks(node, body) {
    splitLinks(body).forEach(function (part) {
      if (!part.href) return node.appendChild(document.createTextNode(part.text));
      var a = el('a', 'ys-link');
      a.href = part.href;
      a.target = '_blank';
      a.rel = 'noopener noreferrer';
      a.textContent = part.text;
      // Following a link must not peel the note off.
      a.addEventListener('click', function (e) { e.stopPropagation(); });
      node.appendChild(a);
    });
  }

  // ------------------------------------------------------------ a note that points to a news item

  // Another plugin can send its note in several languages. Uses the closest one.
  function inMyLanguage(note) {
    var all = note.texts || {};
    note.news_title = (all.default || {}).title || '';
    var l = String(LANG.tag || '').toLowerCase().replace(/_/g, '-');
    while (l && !all[l]) l = l.indexOf('-') > 0 ? l.replace(/-[^-]*$/, '') : '';
    if (l && all[l].body) note.body = all[l].body;
    if (l && all[l].title) note.news_title = all[l].title;
    return note;
  }

  // If the news item is on this page, goes to it and lights it up. Otherwise opens it in a new tab.
  function newsLink(note, close) {
    var here = (note.news_ids || []).map(function (id) { return document.getElementById('news' + id); }).filter(Boolean)[0];
    if (!here && !/^https?:\/\//i.test(note.news_url || '')) return null;
    var a = el('a', 'ys-link ys-news-link');
    a.textContent = note.news_title ? T('see_news', { title: note.news_title }) : T('see_news_plain');
    a.href = here ? '#' + here.id : note.news_url;
    if (!here) { a.target = '_blank'; a.rel = 'noopener noreferrer'; }
    a.addEventListener('keydown', function (e) { if (e.key === 'Enter') e.stopPropagation(); });
    a.addEventListener('click', function (e) {
      e.stopPropagation();   // reading it must not peel the note off
      if (!here) return;
      e.preventDefault();
      close();
      here.scrollIntoView({ block: 'center', behavior: REDUCED ? 'auto' : 'smooth' });
      here.classList.remove('ys-spotlight');
      void here.offsetWidth;   // so that a second visit lights it up again
      here.classList.add('ys-spotlight');
      setTimeout(function () { here.classList.remove('ys-spotlight'); }, 4000);
    });
    return a;
  }

  function byline(note) {
    var when = '';
    if (note.created_on) {
      var d = new Date(String(note.created_on).replace(' ', 'T'));
      if (!isNaN(d)) {
        when = d.toLocaleString(LANG.tag, { month: 'short', day: 'numeric', hour: 'numeric', minute: '2-digit' });
      }
    }
    var who = note.created_by_name || '';
    return (who ? T('byline_name', { name: who }) : '') + (who && when ? ', ' : '') + when;
  }

  // ------------------------------------------------------------ adding a note

  function openForm() {
    if (busy || notes.length >= MAX) return;
    busy = true;
    showToast('');
    var overlay = el('div', 'ys-overlay');
    var big = el('div', 'ys-big ys-paper');   // not a <form>: file previews and other sandboxed frames block submitting one
    big.setAttribute('role', 'dialog');
    big.setAttribute('aria-modal', 'true');
    big.setAttribute('aria-label', T('form_label'));
    var area = document.createElement('textarea');
    area.placeholder = T('placeholder');
    area.setAttribute('aria-label', T('textarea_label'));
    area.maxLength = MAX_LENGTH * 2;   // let people paste, then show what is over
    var error = el('div', 'ys-form-error');
    error.setAttribute('role', 'alert');
    var foot = el('div', 'ys-form-foot');
    var left = el('span', 'ys-left');
    var cancel = el('button', '');
    cancel.type = 'button';
    cancel.textContent = T('cancel');
    var save = el('button', 'ys-save');
    save.type = 'button';
    save.textContent = T('save');
    foot.appendChild(left);
    foot.appendChild(cancel);
    foot.appendChild(save);
    big.appendChild(area);
    big.appendChild(error);
    big.appendChild(foot);
    overlay.appendChild(big);
    document.body.appendChild(overlay);

    function count() {
      var len = area.value.trim().length;
      left.textContent = len > MAX_LENGTH ? T('chars_over', { count: len - MAX_LENGTH }) : T('chars_left', { count: MAX_LENGTH - len });
      left.classList.toggle('ys-over', len > MAX_LENGTH);
      save.disabled = !len || len > MAX_LENGTH;
    }
    function close() {
      document.removeEventListener('keydown', onKey);
      fade(overlay, 1, 0, 200).then(function () { overlay.remove(); addButton.focus(); });
      busy = false;
    }
    function onKey(e) {
      if (e.key === 'Escape') close();
      if (e.key === 'Enter' && (e.metaKey || e.ctrlKey) && !save.disabled) { e.preventDefault(); submit(); }
    }
    function submit() {
      save.disabled = true;
      error.textContent = '';
      request('POST', API, { body: area.value }).then(function (note) {
        document.removeEventListener('keydown', onKey);
        notes.push(note);
        render();
        var small = board.querySelector('.ys-note[data-id="' + note.id + '"]');
        small.classList.add('ys-hidden');
        big.querySelectorAll('textarea, .ys-form-foot, .ys-form-error').forEach(function (n) { n.style.visibility = 'hidden'; });
        var t = el('div', 'ys-text');
        t.textContent = note.body;
        big.insertBefore(t, big.firstChild);
        area.style.display = 'none';
        fade(overlay, 1, 0, 450);
        // The note flies from the form to the corner and sticks.
        zoom(big, small, true).then(function () {
          overlay.remove();
          small.classList.remove('ys-hidden');
          busy = false;
          if (!REDUCED) animate(small, [
            { transform: getComputedStyle(small).transform + ' scale(1.06)' },
            { transform: getComputedStyle(small).transform }
          ], 180, 'ease-out');
        });
      }, function (e) {
        error.textContent = e.message;
        count();
        if (e.code === 'full') {
          request('GET', API).then(function (list) { notes = (list || []).map(inMyLanguage); render(); });
        }
      });
    }
    area.addEventListener('input', count);
    save.addEventListener('click', submit);
    cancel.addEventListener('click', close);
    overlay.addEventListener('click', function (e) { if (e.target === overlay) close(); });
    document.addEventListener('keydown', onKey);
    count();
    fade(overlay, 0, 1, 200);
    if (!REDUCED) animate(big, [{ transform: 'translateY(24px) rotate(-2deg)', opacity: 0 }, { transform: 'none', opacity: 1 }], 260, 'ease-out');
    area.focus();
  }

  // ------------------------------------------------------------ motion

  // Moves `big` between where it sits and where `small` sits on the stack.
  // toSmall false: grows from the stack to the middle. true: shrinks back onto the stack.
  function zoom(big, small, toSmall) {
    var b = big.getBoundingClientRect();
    var s = small.getBoundingClientRect();   // the rotated outline: its centre is the note's centre
    var tx = (s.left + s.width / 2) - (b.left + b.width / 2);
    var ty = (s.top + s.height / 2) - (b.top + b.height / 2);
    var sx = small.offsetWidth / big.offsetWidth, sy = small.offsetHeight / big.offsetHeight;
    var at = 'translate(' + tx + 'px,' + ty + 'px) rotate(' + tilt(+small.dataset.id) + 'deg) scale(' + sx + ',' + sy + ')';
    if (REDUCED) return animate(big, toSmall ? [{ opacity: 1 }, { opacity: 0 }] : [{ opacity: 0 }, { opacity: 1 }], 150);
    var frames = toSmall ? [{ transform: 'none' }, { transform: at }] : [{ transform: at }, { transform: 'none' }];
    return animate(big, frames, toSmall ? 380 : 420, 'cubic-bezier(.2,.8,.25,1)');
  }

  // Bits of yellow paper drifting up and away.
  function flecks(rect) {
    if (REDUCED) return;
    for (var i = 0; i < 36; i++) {
      var f = el('span', 'ys-fleck');
      var x = rect.left + Math.random() * rect.width;
      var y = rect.top + Math.random() * rect.height;
      f.style.left = x + 'px';
      f.style.top = y + 'px';
      var size = 4 + Math.random() * 9;
      f.style.width = f.style.height = size + 'px';
      document.body.appendChild(f);
      var dx = (Math.random() - .5) * 160, dy = -60 - Math.random() * 180, spin = (Math.random() - .5) * 540;
      animate(f, [
        { transform: 'translate(0,0) rotate(0deg)', opacity: .95 },
        { transform: 'translate(' + dx + 'px,' + dy + 'px) rotate(' + spin + 'deg)', opacity: 0 }
      ], 700 + Math.random() * 600, 'ease-out', Math.random() * 250).then(f.remove.bind(f));
    }
  }

  function fade(node, from, to, ms) {
    return animate(node, [{ opacity: from }, { opacity: to }], REDUCED ? 1 : ms, 'ease');
  }

  function animate(node, frames, ms, easing, delay) {
    if (!node.animate) return Promise.resolve();
    var a = node.animate(frames, { duration: ms, easing: easing || 'ease', delay: delay || 0, fill: 'forwards' });
    return new Promise(function (done) {
      a.onfinish = done;
      a.oncancel = done;
    });
  }

  // ------------------------------------------------------------ languages

  // The catalogue for Koha's language tag: "fr-CA" uses "fr-ca" if shipped, else "fr", else
  // English. The same rule as I18N.pm's resolve().
  function pickLanguage(tag) {
    var all = SETUP.i18n || {};
    var l = String(tag || '').toLowerCase().replace(/_/g, '-');
    while (l) {
      if (all[l]) return { tag: tag, t: all[l] };
      l = l.indexOf('-') > 0 ? l.replace(/-[^-]*$/, '') : '';
    }
    return { tag: tag || 'en', t: all.en || {} };
  }

  function T(key, vars) {
    var s = LANG.t[key];
    if (s == null) s = key;
    return String(s).replace(/\{(\w+)\}/g, function (m, k) {
      return vars && Object.prototype.hasOwnProperty.call(vars, k) ? String(vars[k]) : m;
    });
  }

  function el(tag, cls) {
    var n = document.createElement(tag);
    if (cls) n.className = cls;
    return n;
  }

  if (typeof module === 'object' && module.exports) module.exports = { splitLinks: splitLinks };   // for t/links.js

  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', start);
  else start();
})();
