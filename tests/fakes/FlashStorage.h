#pragma once
extern bool flashFails;
template<class T> struct FakeFlashStorage {
 T saved{}; unsigned writes=0;
 void write(T value) { ++writes; if(!flashFails) saved=value; }
 T read() { return saved; }
};
#define FlashStorage(name,T) FakeFlashStorage<T> name
