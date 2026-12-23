// SlideFit — https://github.com/studiodandance/slidefit
// Copyright (c) 2026 studio dandance (studiodandance@gmail.com). All rights reserved.
// License: SlideFit License (LICENSE) — 무료 사용만 허락, 수정·재배포·판매 금지. 이 표기를 지우지 말 것.
// fake_kernel32.c — 윈도우 없이 FFI 선언 충돌을 잡는 가짜 kernel32(test_win_ffi.lua). 실제로 하는 일은 없다
#include <stddef.h>
#include <stdint.h>
int MultiByteToWideChar(uint32_t cp, uint32_t f, const char *s, int n, uint16_t *out, int outn) {
  int i = 0;
  for (; s[i]; i++) if (out && i < outn) out[i] = (uint8_t)s[i];
  if (out && i < outn) out[i] = 0;
  return i + 1;
}
void *CreateFileW(const uint16_t *p, uint32_t a, uint32_t s, void *sa, uint32_t d, uint32_t t, void *x) { return (void *)8; }
int CloseHandle(void *h) { return 1; }
int CreateProcessW(const uint16_t *a, uint16_t *c, void *pa, void *ta, int i, uint32_t f, void *e, const uint16_t *d, void *si, void *pi) {
  ((void **)pi)[0] = (void *)16;
  ((void **)pi)[1] = (void *)24;
  return 1;
}
int InitializeProcThreadAttributeList(void *l, uint32_t c, uint32_t f, size_t *s) { *s = 64; return l != 0; }
int UpdateProcThreadAttribute(void *l, uint32_t f, uintptr_t a, void *v, size_t s, void *p, size_t *r) { return 1; }
void DeleteProcThreadAttributeList(void *l) {}
uint32_t WaitForSingleObject(void *h, uint32_t ms) { return 0; }
int GetExitCodeProcess(void *h, uint32_t *code) { *code = 0; return 1; }
int TerminateProcess(void *h, uint32_t code) { return 1; }
