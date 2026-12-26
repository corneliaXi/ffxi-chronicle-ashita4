/*
 * luabridge.c - libs/LuaCore.dll: a stand-in for the Lua 5.1 C API, for Chronicle on Ashita v4.
 *
 * Chronicle's drawing layer (_chronicle.dll) links against no Lua. It looks for a module called
 * LuaCore.dll (Windower's Lua) and binds 17 lua_* functions from it by name. Ashita v4 keeps its
 * LuaJIT inside addons.dll and exports none of them, so _chronicle.dll cannot be require()d there.
 *
 * This DLL has that name and those 17 functions, on a small value stack of its own. It is not a Lua:
 * it only carries arguments and results. ashita/native.lua drives it through LuaJIT's FFI: it pushes the
 * arguments, calls the module's function, and reads the results back. So it does not depend on the
 * LuaJIT build Ashita ships, and _chronicle.dll stays the original file, byte for byte.
 *
 * One thread only (the game's: Ashita runs addons on it). No C runtime, kernel32 only.
 * Build: sh ashita/src/build.sh
 */
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <stddef.h>
#include <stdint.h>

#define API __declspec(dllexport)

enum { T_NONE = -1, T_NIL = 0, T_BOOLEAN = 1, T_NUMBER = 3, T_STRING = 4, T_TABLE = 5, T_FUNCTION = 6 };
#define GLOBALSINDEX (-10002)
#define STACK 256
#define CHUNK (64 * 1024)

/* the layouts below are declared again in ashita/native.lua */
/* pad: 24 bytes in every 32-bit compiler, whether it aligns a double to 4 or to 8 */
typedef struct { double num; void const* p; int32_t type; int32_t len; int32_t pad; } Value;
typedef char value_is_24_bytes[sizeof(void*) != 4 || sizeof(Value) == 24 ? 1 : -1];
typedef struct { Value key, val; } Entry;
typedef struct { Entry* e; int32_t n, cap; } Table;

typedef struct Chunk { struct Chunk* next; size_t size, used; } Chunk;
typedef struct { Value v[STACK]; int top; int overflow; Chunk* first; } State;
typedef int(__cdecl* CFunction)(State*);

void* __cdecl memcpy(void* d, void const* s, size_t n) {
    char* a = (char*)d;
    char const* b = (char const*)s;
    while (n--) *a++ = *b++;
    return d;
}
void* __cdecl memset(void* d, int c, size_t n) {
    char* a = (char*)d;
    while (n--) *a++ = (char)c;
    return d;
}

/* memory that lives until the next cr_begin */
static void* arena(State* L, size_t n) {
    Chunk* c;
    size_t size;
    if (n > 0x4000000) return NULL;
    n = (n + 15) & ~(size_t)15;
    for (c = L->first; c; c = c->next)
        if (c->size - c->used >= n) {
            void* p = (char*)(c + 1) + c->used;
            c->used += n;
            return p;
        }
    size = n > CHUNK ? n : CHUNK;
    c = (Chunk*)HeapAlloc(GetProcessHeap(), 0, sizeof(Chunk) + size);
    if (!c) return NULL;
    c->size = size;
    c->used = n;
    c->next = L->first;
    L->first = c;
    return c + 1;
}

static Value* at(State* L, int i) {
    if (i > 0) return i <= L->top ? &L->v[i - 1] : NULL;
    if (i < 0 && i >= -L->top) return &L->v[L->top + i];
    return NULL;                                     /* GLOBALSINDEX too: there are no globals */
}
static Value* push(State* L, int type) {
    Value* v;
    if (L->top >= STACK) { L->overflow = 1; return NULL; }
    v = &L->v[L->top++];
    v->num = 0;
    v->p = NULL;
    v->len = 0;
    v->type = type;
    v->pad = 0;
    return v;
}
static size_t length(char const* s) { size_t n = 0; while (s[n]) ++n; return n; }
static int same(char const* a, char const* b) { while (*a && *a == *b) ++a, ++b; return *a == *b; }

/* ---- what ashita/native.lua calls ---- */

API int __cdecl cr_bridge_version(void) { return 1; }

API State* __cdecl cr_new(void) { return (State*)HeapAlloc(GetProcessHeap(), HEAP_ZERO_MEMORY, sizeof(State)); }

API void __cdecl cr_free(State* L) {
    Chunk* c = L ? L->first : NULL;
    while (c) { Chunk* n = c->next; HeapFree(GetProcessHeap(), 0, c); c = n; }
    if (L) HeapFree(GetProcessHeap(), 0, L);
}

/* before the arguments of a call: an empty stack; the last call's results are gone */
API void __cdecl cr_begin(State* L) {
    Chunk* c = L->first;
    L->top = 0;
    L->overflow = 0;
    while (c && c->next) {                           /* keep one chunk */
        Chunk* n = c->next;
        HeapFree(GetProcessHeap(), 0, c);
        c = n;
    }
    if (c) c->used = 0;
    L->first = c;
}

/* a string that is not copied: the caller keeps it alive over the call (a Lua string argument) */
API void __cdecl cr_pushref(State* L, char const* s, int len) {
    Value* v = push(L, T_STRING);
    if (v) { v->p = s; v->len = len; }
}

/* -> how many results, the first at *out; -1 when the stack ran out */
API int __cdecl cr_call(State* L, CFunction f, Value** out) {
    int n = f(L);
    if (L->overflow || n < 0 || n > L->top) return -1;
    *out = &L->v[L->top - n];
    return n;
}

/* ---- the Lua 5.1 names _chronicle.dll binds ---- */

API void __cdecl lua_createtable(State* L, int narr, int nrec) {
    Value* v = push(L, T_TABLE);
    Table* t;
    if (!v) return;
    t = (Table*)arena(L, sizeof(Table));
    if (!t) { L->overflow = 1; v->type = T_NIL; return; }
    t->n = 0;
    t->cap = (narr > 0 ? narr : 0) + (nrec > 0 ? nrec : 0);
    if (t->cap > 65536) t->cap = 65536;
    t->e = t->cap ? (Entry*)arena(L, sizeof(Entry) * (size_t)t->cap) : NULL;
    if (!t->e) t->cap = 0;
    v->p = t;
}

/* pops the value on top into t[key]; a key set twice is there twice, and the later one wins when read */
static void store(State* L, int idx, Value const* key) {
    Value* tv = at(L, idx);
    Value* top = at(L, -1);
    if (!top) return;
    if (tv && tv->type == T_TABLE) {
        Table* t = (Table*)tv->p;
        if (t->n >= t->cap) {
            int cap = t->cap ? t->cap * 2 : 8;
            Entry* e = (Entry*)arena(L, sizeof(Entry) * (size_t)cap);
            if (e) {
                if (t->n) memcpy(e, t->e, sizeof(Entry) * (size_t)t->n);
                t->e = e;
                t->cap = cap;
            }
        }
        if (t->n < t->cap) {
            t->e[t->n].key = *key;
            t->e[t->n].val = *top;
            ++t->n;
        } else {
            L->overflow = 1;
        }
    }
    --L->top;
}

static char* copy(State* L, char const* s, size_t n) {
    char* d = (char*)arena(L, n + 1);
    if (!d) { L->overflow = 1; return NULL; }
    memcpy(d, s, n);
    d[n] = 0;
    return d;
}

API void __cdecl lua_setfield(State* L, int idx, char const* k) {
    Value key;
    size_t n = length(k);
    key.num = 0;
    key.type = T_STRING;
    key.len = (int32_t)n;
    key.p = copy(L, k, n);
    if (!key.p) { if (L->top > 0) --L->top; return; }
    store(L, idx, &key);
}

API void __cdecl lua_rawseti(State* L, int idx, int i) {
    Value key;
    key.num = i;
    key.type = T_NUMBER;
    key.len = 0;
    key.p = NULL;
    store(L, idx, &key);
}

API void __cdecl lua_getfield(State* L, int idx, char const* k) {
    Value* tv = at(L, idx);
    Value found;
    Value* v;
    int i;
    memset(&found, 0, sizeof found);
    if (tv && tv->type == T_TABLE) {
        Table* t = (Table*)tv->p;
        for (i = t->n - 1; i >= 0; --i)
            if (t->e[i].key.type == T_STRING && same((char const*)t->e[i].key.p, k)) { found = t->e[i].val; break; }
    }
    v = push(L, T_NIL);
    if (v) *v = found;
}

API void __cdecl lua_pushvalue(State* L, int idx) {
    Value* s = at(L, idx);
    Value c;
    Value* v;
    memset(&c, 0, sizeof c);
    if (s) c = *s;
    v = push(L, T_NIL);
    if (v) *v = c;
}
API void __cdecl lua_pushcclosure(State* L, CFunction f, int n) {
    Value* v;
    if (n > 0) L->top = n <= L->top ? L->top - n : 0;     /* no upvalues here; _chronicle.dll uses none */
    v = push(L, T_FUNCTION);
    if (v) v->p = (void const*)(uintptr_t)f;
}
API void __cdecl lua_pushlstring(State* L, char const* s, size_t n) {
    Value* v = push(L, T_STRING);
    if (!v) return;
    v->p = copy(L, s, n);
    v->len = (int32_t)n;
    if (!v->p) { v->type = T_NIL; v->len = 0; }
}
API void __cdecl lua_pushstring(State* L, char const* s) {
    if (s) lua_pushlstring(L, s, length(s)); else push(L, T_NIL);
}
API void __cdecl lua_pushnumber(State* L, double n) { Value* v = push(L, T_NUMBER); if (v) v->num = n; }
API void __cdecl lua_pushboolean(State* L, int b) { Value* v = push(L, T_BOOLEAN); if (v) v->num = b ? 1 : 0; }
API void __cdecl lua_pushnil(State* L) { push(L, T_NIL); }

API void __cdecl lua_settop(State* L, int idx) {
    int want = idx >= 0 ? idx : L->top + idx + 1;
    if (want < 0) want = 0;
    if (want > STACK) { want = STACK; L->overflow = 1; }
    while (L->top < want) push(L, T_NIL);
    L->top = want;
}
API int __cdecl lua_gettop(State* L) { return L->top; }
API int __cdecl lua_type(State* L, int idx) { Value* v = at(L, idx); return v ? v->type : T_NONE; }
API int __cdecl lua_toboolean(State* L, int idx) {
    Value* v = at(L, idx);
    return v && v->type != T_NIL && !(v->type == T_BOOLEAN && v->num == 0);
}
API double __cdecl lua_tonumber(State* L, int idx) { Value* v = at(L, idx); return v && v->type == T_NUMBER ? v->num : 0; }
API char const* __cdecl lua_tolstring(State* L, int idx, size_t* len) {
    Value* v = at(L, idx);
    int ok = v && v->type == T_STRING;
    if (len) *len = ok ? (size_t)v->len : 0;
    return ok ? (char const*)v->p : NULL;
}

/* _chronicle.dll keeps these functions' addresses for as long as it is loaded, and it may outlive one
 * addon load by a moment (its decode thread), so this DLL stays in the process once loaded. */
BOOL WINAPI DllMain(HINSTANCE self, DWORD reason, LPVOID reserved) {
    (void)reserved;
    if (reason == DLL_PROCESS_ATTACH) {
        HMODULE m;
        DisableThreadLibraryCalls(self);
        GetModuleHandleExA(GET_MODULE_HANDLE_EX_FLAG_PIN | GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS, (LPCSTR)(uintptr_t)&DllMain, &m);
    }
    return TRUE;
}
