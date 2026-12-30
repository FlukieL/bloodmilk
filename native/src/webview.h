#pragma once
#include <functional>
struct ICoreWebView2Environment;
namespace bm {
// Host thread only. Calls back with the shared environment, or null on failure.
void webview_environment(std::function<void(ICoreWebView2Environment *)> done);
void webview_release();
} // namespace bm
