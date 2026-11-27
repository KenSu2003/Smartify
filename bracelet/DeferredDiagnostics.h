#pragma once
#include <cstddef>
#include <cstdint>
#include <cstdio>
#include <cstring>

namespace smartify {
// Queue USB diagnostics while a preview is active so blocking writes cannot delay
// the next motor transition. When the queue fills, drop and count new records.
class DeferredDiagnostics {
public:
  void line(const char* text) {
    if (count_==kCapacity) { if (dropped_!=UINT32_MAX) ++dropped_; return; }
    std::snprintf(lines_[(head_+count_)%kCapacity],kWidth,"%s",text); ++count_;
  }
  void packet(const char* label,const uint8_t* bytes,size_t size) {
    char text[kWidth]; size_t used=size_t(std::snprintf(text,sizeof(text),"%s",label));
    for (size_t i=0;i<size && used+3<sizeof(text);++i)
      used+=size_t(std::snprintf(text+used,sizeof(text)-used," %02X",unsigned(bytes[i])));
    line(text);
  }
  template<class Sink> void flushOne(bool previewActive,Sink& sink) {
    if (previewActive || (!count_ && !dropped_)) return;
    if (!sink) return; // Even this conversion can block on the pinned SAMD core.
    // Alternate overflow notices with queued lines so retries cannot hide errors.
    if (dropped_ && (reportDrops_ || !count_)) {
      char notice[kWidth]; std::snprintf(notice,sizeof(notice),"DIAGNOSTICS dropped %lu records",static_cast<unsigned long>(dropped_));
      dropped_=0; reportDrops_=false; sink.println(notice); return;
    }
    sink.println(lines_[head_]); head_=(head_+1)%kCapacity; --count_; reportDrops_=true;
  }
private:
  static constexpr size_t kCapacity=12,kWidth=96;
  char lines_[kCapacity][kWidth]{};
  size_t head_=0,count_=0;
  uint32_t dropped_=0;
  bool reportDrops_=true;
};
}
