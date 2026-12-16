#ifndef V3D_CONTEXT_H
#define V3D_CONTEXT_H
#ifdef _MSC_VER
#define V3D_TLS __declspec(thread)
#else
#define V3D_TLS __thread
#endif

extern int GC_thread_is_registered(void);

/* Only the creating thread can walk its list of live contexts. */
static V3D_TLS void *v3d_active_context;
static V3D_TLS int v3d_registered_worker;
static inline void *v3d_tls_current(void) { return v3d_active_context; }
static inline void v3d_tls_select(void *p) { v3d_active_context = p; }
static inline int v3d_tls_registered(void) { return v3d_registered_worker; }
static inline void v3d_tls_register(int value) { v3d_registered_worker = value; }
#endif
