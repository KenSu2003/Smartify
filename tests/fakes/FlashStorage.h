#pragma once
extern bool flashFails;
template<class T> struct FakeFlashStorage {
 T saved{}; unsigned writes=0;
 void write(T value) { ++writes; if(!flashFails) saved=value; }
 T read() { return saved; }
};
#define FlashStorage(name,T) FakeFlashStorage<T> name
#include <cstdint>
#include <cstring>
struct FakeRawFlash {
 uint8_t* bytes;size_t size;
 FakeRawFlash(uint8_t* p,size_t n):bytes(p),size(n){}
 void erase(){if(!flashFails)std::memset(bytes,0xff,size);}
 void write(const void* p){if(!flashFails)std::memcpy(bytes,p,size);}
};
#define Flash(name,size) alignas(4) static uint8_t _data##name[size]{}; FakeRawFlash name(_data##name,size)
