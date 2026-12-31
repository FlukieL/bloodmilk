// The page talks to WebView2 on Windows. This gives WebKit the same few names, draws
// the play button, whose shape style.css sets in a way WebKit does not know, and hides
// the page's own window buttons, because the system draws a title bar here.
#pragma once
#define BM_PANEL_SCRIPT R"js(
(() => {
  const heard = [];
  window.chrome = { webview: {
    postMessage: s => window.webkit.messageHandlers.bloodmilk.postMessage(s),
    // Files go across whole. bm::panel_said keeps a copy.
    postMessageWithAdditionalObjects: async (what, files) => { for (const f of files) { const data = await new Promise(done => { const r = new FileReader(); r.onload = () => done(r.result); r.onerror = () => done(''); r.readAsDataURL(f); }); if (data) window.webkit.messageHandlers.bloodmilk.postMessage('\u0001' + (/\.\w+$/.test(f.name) ? f.name : f.name + '.' + (f.type.split('/')[1] || 'png')) + '\u0001' + data.slice(data.indexOf(',') + 1)); } },
    addEventListener: (kind, f) => { if (kind === 'message') heard.push(f); }
  } };
  Object.defineProperty(window, 'bloodmilkReceive', { value: data => { for (const f of heard) f({ data }); } });
  if (!CSS.supports('d', 'path("M0 0")')) document.addEventListener('DOMContentLoaded', () => {
    const b = document.getElementById('auto');
    const draw = () => {
      const on = b.classList.contains('going');
      b.querySelector('.one').setAttribute('d', on ? 'M5 4L8 4L8 16L5 16Z' : 'M5 4L10.2 7L10.2 13L5 16Z');
      b.querySelector('.two').setAttribute('d', on ? 'M12 4L15 4L15 16L12 16Z' : 'M10 6.9L15.5 10L15.5 10L10 13.1Z');
    };
    draw();
    new MutationObserver(draw).observe(b, { attributeFilter: ['class'] });
  });
})();
)js"
#define BM_PANEL_STYLE \
    "body { font-family: system-ui, sans-serif !important; } header { padding-right: 12px !important; } header .window { display: none !important; }" \
    " select { appearance: none !important; background-color: var(--bg) !important; color: var(--text) !important; }"
