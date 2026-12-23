#include "mem_io.h"
#include <stdarg.h>
#include <stdlib.h>
#include <string.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct File {
  char name[32];
  char* buffer;
  size_t size;
  size_t cursor;
  struct File* next;
} File;

File* files = NULL;

// Stub for getenv: always returns NULL in WASM (no environment variables)
char* fakeGetenv(const char* name) { return NULL; }

// Replacement for file-io commands, so that there is no dependency on wasi_snapshot_preview1
FILE* fOpen(const char* filename, const char* mode) {
  struct File* filePtr = files;
  while (filePtr != NULL) {
    if (!strcmp(filePtr->name, filename)) {
      filePtr->cursor = 0;
      return (FILE*)filePtr;
    }
    filePtr = filePtr->next;
  }

  return NULL;
}

// Stores [contents] as the file [path]. Takes ownership of [contents] (a
// malloc'ed block): it is kept, or freed when the file is not stored.
//
// Returns 1 when the file exists afterwards, else 0.
int write_file(const char* path, char* contents, size_t len, int forceOverwrite) {
  File* file = (File*)fOpen(path, "");
  if (file != NULL) {
    if (!forceOverwrite) {
      free(contents);
      return 1;
    }
    free(file->buffer);
  } else {
    file = strlen(path) < sizeof(file->name) ? (File*)malloc(sizeof(File)) : NULL;
    if (file == NULL) {
      free(contents);
      return 0;
    }
    strcpy(file->name, path);
    file->next = files;
    files = file;
  }

  file->buffer = contents;
  file->size = len;
  file->cursor = 0;

  return 1;
}

int fClose(FILE* stream) {
  if (stream == NULL) {
    return -1;
  }

  File* file = (File*)stream;
  file->cursor = 0;
  return 0;
}

int fSeek(FILE* stream, long int offset, int origin) {
  File* file = (File*)stream;
  if (file == NULL) {
    return -1;
  }
  long base = 0;
  switch (origin) {
  case SEEK_SET:
    break;
  case SEEK_CUR:
    base = (long)file->cursor;
    break;
  case SEEK_END:
    base = (long)file->size;
    break;
  default:
    return -1;
  }
  if (base + offset < 0) {
    return -1;
  }
  // As in C, a position behind the end is allowed: fRead then reads nothing.
  file->cursor = (size_t)(base + offset);
  return 0;
}

long fTell(FILE* stream) {
  File* file = (File*)stream;
  if (file == NULL) {
    return 0;
  }
  return (long)file->cursor;
}

size_t fRead(void* ptr, size_t size, size_t count, FILE* stream) {
  if (stream == NULL || size == 0) {
    return 0;
  }
  File* file = (File*)stream;
  const size_t available = file->cursor < file->size ? file->size - file->cursor : 0;
  // Whole items only. The last one may end exactly at the end of the file.
  const size_t readable = available / size;
  const size_t readCount = count < readable ? count : readable;
  memcpy(ptr, file->buffer + file->cursor, readCount * size);
  file->cursor += readCount * size;

  return readCount;
}

size_t fWrite(const void* ptr, size_t size, size_t count, FILE* stream) { return 0; }

void fRewind(FILE* stream) {
  File* file = (File*)stream;
  if (file == NULL) {
    return;
  }
  file->cursor = 0;
}

char* fGets(char* str, int n, FILE* stream) {
  if (stream == NULL || n < 1) {
    return NULL;
  }
  File* file = (File*)stream;
  char* ptr = str;
  while (--n > 0 && file->cursor < file->size) {
    char next = file->buffer[file->cursor++];
    *ptr++ = next;
    if (next == '\n') {
      break;
    }
  }
  if (ptr == str) {
    return NULL;
  }
  *ptr = 0;
  return str;
}

int printF(const char* format, ...) {
#ifndef NDEBUG
  va_list arglist;
  va_start(arglist, format);
  vprintf(format, arglist);
  va_end(arglist);
#endif // NDEBUG
  return 0;
}

#ifdef __cplusplus
}
#endif
