/* heap.c -- malloc/free over the kernel's own page allocator.
 *
 * cc65's malloc takes its heap from a linker HEAP area, and a task binary has
 * none (none.lib's `_heap.o` leaves the heap empty, so its malloc returns
 * NULL). kMalloc is this machine's allocator: whole pool pages, owned by the
 * task, freed on exit, shadowed for eviction. So malloc is a page rounding and
 * free is kFree -- nothing to track, because kFree takes the pointer and knows
 * the block's own page count.
 */

#include <stdlib.h>
#include <gos.h>

void * __fastcall__ malloc (size_t size)
{
    unsigned pages = (unsigned)(size + 255) >> 8;

    if (size == 0 || pages > 64) {          /* MAX_MALLOC_PAGES */
        return 0;
    }
    return kMalloc ((unsigned char)pages);
}

void __fastcall__ free (void *p)
{
    if (p != 0) {
        kFree (p);
    }
}
