/* V's minimal Win32 preamble can omit the types used by its generated DllMain.
   Including windows.h here would redeclare other runtime types. */
#ifndef DLL_PROCESS_ATTACH
typedef void *HINSTANCE;
typedef void *LPVOID;
#define DLL_PROCESS_ATTACH 1
#define DLL_PROCESS_DETACH 0
#endif
#ifndef TRUE
#define TRUE 1
#endif
