// Use the functions on Darwin. The macros dereference CFabric's void * arguments.
#include <signal.h>
#ifdef __APPLE__
#undef sigaddset
#undef sigemptyset
#endif
