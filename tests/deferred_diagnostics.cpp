#include "../firmware/SmartifyBracelet/DeferredDiagnostics.h"
#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <string>
#include <vector>

#define CHECK(x) do { if (!(x)) { std::fprintf(stderr,"FAIL line %d: %s\n",__LINE__,#x); std::exit(1); } } while(0)
struct Output {
  bool open=true;
  unsigned checks=0;
  std::vector<std::string> lines;
  explicit operator bool() { ++checks; return open; }
  void println(const char* line) { lines.emplace_back(line); }
};
int main() {
  smartify::DeferredDiagnostics diagnostics;
  Output output;
  diagnostics.line("Radio startup failed");
  for(unsigned i=0;i<20;++i) diagnostics.line("Retry queued");
  diagnostics.flushOne(true,output);
  CHECK(output.lines.empty() && output.checks==0);
  output.open=false; diagnostics.flushOne(false,output);
  CHECK(output.lines.empty()); output.open=true;
  // Continued failures must not hide the original error behind overflow notices.
  for(unsigned i=0;i<30;++i) {
    diagnostics.line("Retry queued");
    const auto count=output.lines.size();
    diagnostics.flushOne(false,output);
    CHECK(output.lines.size()==count+1);
  }
  CHECK(std::find(output.lines.begin(),output.lines.end(),"Radio startup failed")!=output.lines.end());
  CHECK(std::any_of(output.lines.begin(),output.lines.end(),[](const std::string& line){return line.find("DIAGNOSTICS dropped ")==0;}));
  for(unsigned i=0;i<30;++i) diagnostics.flushOne(false,output);
  diagnostics.line("Radio ready"); diagnostics.flushOne(false,output);
  CHECK(output.lines.back()=="Radio ready");
  std::puts("PASS: overflow preserves queued diagnostics and motor playback defers USB output");
}
