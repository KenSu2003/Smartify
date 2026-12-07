#pragma once
#include <cstdint>
struct TestController {
  int leRand(uint8_t* nonce) { nonce[0] = 9; return 0; }
};
extern TestController HCI;
