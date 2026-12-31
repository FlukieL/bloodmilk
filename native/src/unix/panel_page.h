// The page talks to WebView2 on Windows. This gives WebKit the same few names, and
// hides the page's own window buttons, because the system draws a title bar here.
#pragma once
#define BM_PANEL_SCRIPT \
    "(() => { const heard = []; window.chrome = { webview: {" \
    " postMessage: s => window.webkit.messageHandlers.bloodmilk.postMessage(s)," \
    " addEventListener: (kind, f) => { if (kind === 'message') heard.push(f); } } };" \
    " Object.defineProperty(window, 'bloodmilkReceive', { value: data => { for (const f of heard) f({ data }); } }); })();"
#define BM_PANEL_STYLE \
    "body { font-family: system-ui, sans-serif !important; } header { padding-right: 12px !important; } header .window { display: none !important; }"
