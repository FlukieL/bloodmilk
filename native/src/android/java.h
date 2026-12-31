// The parts of Android that only Java can reach. MainActivity.java has the other half.
#pragma once
#include <string>
namespace bm {
int java_fetch(const std::string &url, std::string &body); // HTTP status, 0 = failed
bool java_open(const std::string &url);
std::string java_library_dir();
}
